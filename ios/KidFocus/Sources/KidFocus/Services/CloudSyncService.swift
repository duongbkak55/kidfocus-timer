// CloudSyncService — đồng bộ hai chiều với Firestore theo hợp đồng sync v2
// (port ở KidFocusCore/Sync, khớp shared/sync/sync-v2.js và SyncV2Model.kt của Android).
//
// Layout: users/{uid}/{collection}/{docId}   (tasks, routines, completions, sessions, profiles)
//         users/{uid}/dayLogs/{id}            (DayLogCloud codec, LWW theo updated_at)
//         users/{uid}/sync/settings           (một doc LWW — KHÔNG gồm PIN/onboarding)
//         users/{uid}/sync/meta               (schemaVersion 2, migratedAtMillis)
//         users/{uid}/backups/current         (snapshot v1 cũ — chỉ đọc để migrate một lần)
//
// Xung đột: SyncV2.pickWinner (LWW theo updatedAtMillis, hoà thì deviceId; completions theo
// chính sách ON_TIME/sớm hơn). Local xoá = tombstone (journal ở UserDefaults) để không bị
// "hồi sinh" khi thiết bị khác chưa kịp nhận bản xoá.

import FirebaseFirestore
import Foundation
import KidFocusCore
import Observation

enum CloudSyncError: LocalizedError, Equatable {
    case notConfigured
    case signInRequired
    case auth(String)
    case sync(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Chưa có GoogleService-Info.plist nên app đang chạy local-only."
        case .signInRequired: return "Hãy đăng nhập (hoặc vào ẩn danh) trước khi đồng bộ."
        case .auth(let message): return message
        case .sync(let message): return message
        }
    }
}

@MainActor
@Observable
final class CloudSyncService {
    enum Status: Equatable {
        case idle
        case running
        case success(Date)
        case failure(String)
    }

    private(set) var status: Status = .idle

    var lastSyncAt: Date? {
        let t = UserDefaults.standard.double(forKey: "cloud.lastSyncAt")
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    /// Device ID ổn định cho một bản cài (dùng làm tie-break LWW).
    static var deviceId: String {
        let key = "cloud.deviceId"
        if let existing = UserDefaults.standard.string(forKey: key) { return existing }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }

    func syncNow(store: AppStore, firebase: FirebaseManager) async {
        status = .running
        do {
            try await performSync(store: store, firebase: firebase)
            status = .success(Date())
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "cloud.lastSyncAt")
        } catch {
            status = .failure(error.localizedDescription)
        }
    }

    // MARK: - Sync chính

    private func performSync(store: AppStore, firebase: FirebaseManager) async throws {
        guard firebase.isConfigured else { throw CloudSyncError.notConfigured }
        guard let uid = firebase.currentUID else { throw CloudSyncError.signInRequired }
        guard let db = firebase.firestore() else { throw CloudSyncError.notConfigured }
        let deviceId = Self.deviceId
        let now = AppStore.nowMillis()
        let userRef = db.collection("users").document(uid)

        try await ensureMetaAndMigrateV1(db: db, userRef: userRef, now: now, deviceId: deviceId)

        var pendingWrites: [SyncDoc] = []

        // 5 collection của sync v2
        for collection in SyncV2.collections {
            let snapshot = try await userRef.collection(collection).getDocuments()
            var remote: [String: SyncParsed] = [:]
            for doc in snapshot.documents {
                if let parsed = SyncV2.fromDoc(collection, doc.documentID, doc.data().mapValues(SyncValue.fromJSON)) {
                    remote[doc.documentID] = parsed
                }
            }
            let local = localParsed(collection, store: store, deviceId: deviceId)
            for id in Set(local.keys).union(remote.keys) {
                let l = local[id]
                let r = remote[id]
                let winnerIsLocal = SyncV2.pickWinner(collection, l, r) == .local
                let winner = winnerIsLocal ? l : r
                guard let w = winner else { continue }
                if winnerIsLocal {
                    pendingWrites.append(SyncDoc(collection: collection, id: id, data: envelope(w)))
                }
                applyToStore(collection: collection, parsed: w, store: store)
            }
        }

        // dayLogs (codec riêng DayLogCloud, LWW theo updated_at)
        try await syncDayLogs(userRef: userRef, store: store, pendingWrites: &pendingWrites)

        // settings (một doc LWW)
        try await syncSettings(userRef: userRef, store: store, deviceId: deviceId, pendingWrites: &pendingWrites)

        // ghi các doc local thắng lên cloud theo batch (Firestore giới hạn 500 writes/batch)
        try await commitWrites(db: db, userRef: userRef, writes: pendingWrites)

        store.refresh()
    }

    /// users/{uid}/sync/meta + migrate một lần từ snapshot v1 (backups/current) nếu có.
    private func ensureMetaAndMigrateV1(db: Firestore, userRef: DocumentReference, now: Int64, deviceId: String) async throws {
        let metaRef = userRef.collection("sync").document("meta")
        let metaSnap = try await metaRef.getDocument()
        guard !metaSnap.exists else { return }
        let backupSnap = try? await userRef.collection("backups").document("current").getDocument()
        if let data = backupSnap?.data(), backupSnap?.exists == true {
            let snapshot = data.mapValues(SyncValue.fromJSON)
            if snapshot["schemaVersion"]?.intValue == 1 {
                let migration = try SyncV2.migrateV1(snapshot, nowMillis: now, deviceId: deviceId)
                try await commitWrites(db: db, userRef: userRef, writes: migration.docs)
                if let settings = migration.settings {
                    try await userRef.collection("sync").document("settings")
                        .setData(settings.mapValues(\.anyValue))
                }
            }
        }
        try await metaRef.setData([
            "schemaVersion": NSNumber(value: SyncV2.schemaVersion),
            "migratedAtMillis": NSNumber(value: now),
        ])
    }

    // MARK: - Local → SyncParsed (kể cả tombstone)

    private func localParsed(_ collection: String, store: AppStore, deviceId: String) -> [String: SyncParsed] {
        var out: [String: SyncParsed] = [:]
        func add(_ entity: [String: SyncValue], updatedAt: Int64, deleted: Bool = false) {
            guard let doc = try? SyncV2.toDoc(collection, entity, nowMillis: updatedAt, deviceId: deviceId, deleted: deleted),
                  let parsed = SyncV2.fromDoc(collection, doc.id, doc.data) else { return }
            out[doc.id] = parsed
        }
        switch collection {
        case "tasks":
            for r in store.taskRecords { add(SyncMapping.taskEntity(r), updatedAt: r.updatedAt) }
        case "sessions":
            for r in store.sessionRecords { add(SyncMapping.sessionEntity(r), updatedAt: r.updatedAt) }
        case "routines":
            for r in store.routines { add(SyncMapping.routineEntity(r), updatedAt: r.updatedAt) }
        case "completions":
            for r in store.routineCompletions { add(SyncMapping.completionEntity(r), updatedAt: r.updatedAt) }
        case "profiles":
            for p in store.profiles { add(SyncMapping.profileEntity(p), updatedAt: p.updatedAt) }
        default:
            break
        }
        for (docId, tomb) in store.tombstones(collection) {
            add(tomb.entity, updatedAt: tomb.updatedAtMillis, deleted: true)
        }
        return out
    }

    private func envelope(_ parsed: SyncParsed) -> [String: SyncValue] {
        var data = parsed.entity
        data["updatedAtMillis"] = .int(parsed.updatedAtMillis)
        data["deviceId"] = .string(parsed.deviceId)
        data["deleted"] = .bool(parsed.deleted)
        data["schemaVersion"] = .int(SyncV2.schemaVersion)
        return data
    }

    /// Áp winner xuống SwiftData (remote thắng) — local thắng thì store đã đúng sẵn.
    private func applyToStore(_ collection: String, parsed: SyncParsed, store: AppStore) {
        if parsed.deleted {
            store.applyRemoteTombstone(collection, docId: parsed.id, entity: parsed.entity, millis: parsed.updatedAtMillis)
            return
        }
        switch collection {
        case "tasks":
            if let task = SyncMapping.taskFromEntity(parsed.entity) {
                store.upsertTask(task, syncUpdatedAt: parsed.updatedAtMillis)
                store.clearTombstone(collection, docId: parsed.id)
            }
        case "sessions":
            if let session = SyncMapping.sessionFromEntity(parsed.entity) {
                store.upsertSession(session, syncUpdatedAt: parsed.updatedAtMillis)
                store.clearTombstone(collection, docId: parsed.id)
            }
        case "routines":
            if let routine = SyncMapping.routineFromEntity(parsed.entity) {
                store.upsertRoutine(routine, syncUpdatedAt: parsed.updatedAtMillis)
                store.clearTombstone(collection, docId: parsed.id)
            }
        case "completions":
            store.applyCloudCompletion(parsed)
        case "profiles":
            store.applyCloudProfile(parsed)
        default:
            break
        }
    }

    // MARK: - dayLogs

    private func syncDayLogs(userRef: DocumentReference, store: AppStore, pendingWrites: inout [SyncDoc]) async throws {
        let snapshot = try await userRef.collection("dayLogs").getDocuments()
        var remote: [String: DayLogEntry] = [:]
        for doc in snapshot.documents {
            if let entry = DayLogCloud.fromCloud(doc.documentID, doc.data()) {
                remote[doc.documentID] = entry
            }
        }
        let local = Dictionary(uniqueKeysWithValues: store.dayLogEntries.map { ($0.id, $0) })
        for id in Set(local.keys).union(remote.keys) {
            let l = local[id]
            let r = remote[id]
            let winner = newerDayLog(l, r ?? DayLogEntry(
                id: id, profileId: "", date: .today(), name: "", category: .other,
                startMinute: 0, source: .manual, createdAt: 0, updatedAt: -1
            ))
            let winnerIsLocal = l != nil && winner == l
            if winnerIsLocal, let l {
                var data = DayLogCloud.toCloud(l)
                data["updatedAtMillis"] = NSNumber(value: l.updatedAt)
                data["deviceId"] = Self.deviceId
                pendingWrites.append(SyncDoc(collection: "dayLogs", id: id, data: data.mapValues(SyncValue.fromJSON)))
            } else if let r {
                if l != r { store.upsertDayLog(r, touchUpdatedAt: false) }
            }
        }
    }

    // MARK: - settings

    private func syncSettings(userRef: DocumentReference, store: AppStore, deviceId: String, pendingWrites: inout [SyncDoc]) async throws {
        let ref = userRef.collection("sync").document("settings")
        let snap = try await ref.getDocument()
        let remoteData = snap.exists ? snap.data()?.mapValues(SyncValue.fromJSON) : nil
        let remoteParsed = remoteData.map(SyncV2.parseSettings)
        let remoteUpdatedAt = remoteData?["updatedAtMillis"]?.intValue ?? 0

        let record = store.settingsRecord()
        let localEntity = SyncMapping.settingsEntity(record, anchors: store.anchors, plan: store.plan)
        let localUpdatedAt = record.updatedAt

        if localUpdatedAt > remoteUpdatedAt || remoteParsed == nil {
            var data = localEntity
            data["updatedAtMillis"] = .int(max(localUpdatedAt, 1))
            data["deviceId"] = .string(deviceId)
            data["deleted"] = .bool(false)
            data["schemaVersion"] = .int(SyncV2.schemaVersion)
            pendingWrites.append(SyncDoc(collection: "sync/settings", id: "settings", data: data))
        } else if let remoteParsed {
            store.applyCloudSettings(remoteParsed, syncUpdatedAt: remoteUpdatedAt)
        }
    }

    // MARK: - Batch writes

    private func commitWrites(db: Firestore, userRef: DocumentReference, writes: [SyncDoc]) async throws {
        var batch = db.batch()
        var count = 0
        func flush() async throws {
            if count > 0 {
                try await batch.commit()
                batch = db.batch()
                count = 0
            }
        }
        for doc in writes {
            let ref: DocumentReference
            if doc.collection == "sync/settings" {
                ref = userRef.collection("sync").document("settings")
            } else {
                ref = userRef.collection(doc.collection).document(doc.id)
            }
            batch.setData(doc.data.mapValues(\.anyValue), forDocument: ref)
            count += 1
            if count >= 450 { try await flush() }
        }
        try await flush()
    }
}
