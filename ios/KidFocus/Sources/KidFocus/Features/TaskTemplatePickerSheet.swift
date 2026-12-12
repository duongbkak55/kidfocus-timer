// TaskTemplatePickerSheet — thư viện 23 mẫu hoạt động chia theo 4 danh mục + tìm kiếm song ngữ
// (port TaskTemplatePicker.kt của Android dùng chung KidFocusCore.TaskType / TaskCategory).

import KidFocusCore
import SwiftUI

@MainActor
struct TaskTemplatePickerSheet: View {
    let onSelect: (TaskType) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private let popularOrder: [TaskType] = [
        .learningGames, .homework, .testPractice, .reading,
        .dinner, .bath, .brushTeeth, .sleep,
    ]

    private var allTemplates: [TaskType] {
        TaskType.allCases.filter { $0 != .custom }
    }

    private var normalizedQuery: String {
        Self.normalize(query)
    }

    private var searchResults: [TaskType] {
        guard !normalizedQuery.isEmpty else { return [] }
        return allTemplates.filter { type in
            Self.normalize(type.displayName).contains(normalizedQuery)
                || Self.searchAliases(for: type).contains(normalizedQuery)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchBar
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)

                List {
                    if !normalizedQuery.isEmpty {
                        Section("Kết quả tìm kiếm") {
                            if searchResults.isEmpty {
                                Text("Không tìm thấy mẫu phù hợp. Bạn có thể chọn \"Tự tạo\" bên dưới.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else {
                                ForEach(searchResults, id: \.rawValue) { type in
                                    templateRow(type)
                                }
                            }
                            templateRow(.custom)
                        }
                    } else {
                        Section("⭐ Phổ biến") {
                            ForEach(popularOrder, id: \.rawValue) { type in
                                templateRow(type)
                            }
                        }

                        let grouped = TaskType.byCategory()
                        ForEach(TaskCategory.allCases, id: \.rawValue) { category in
                            if let items = grouped[category], !items.isEmpty {
                                Section("\(category.emoji) \(category.displayName)") {
                                    ForEach(items, id: \.rawValue) { type in
                                        templateRow(type)
                                    }
                                }
                            }
                        }

                        Section("✨ Tùy chỉnh") {
                            templateRow(.custom)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .navigationTitle("Thư viện mẫu (\(TaskType.allCases.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "common.cancel")) { dismiss() }
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Tìm hoạt động (vd: toán, đọc sách, tắm, ngủ...)", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }

    private func templateRow(_ type: TaskType) -> some View {
        Button {
            onSelect(type)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Text(type.emoji)
                    .font(.system(size: 24))
                    .frame(width: 40, height: 40)
                    .background(Color.accentColor.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.displayName)
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(String(format: "%02d:%02d • %d phút", type.defaultHour, type.defaultMinute, type.defaultFocusMinutes))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private static func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
    }

    private static func searchAliases(for type: TaskType) -> String {
        switch type {
        case .breakfast, .lunch, .dinner:
            "meal food an com bua sang trua toi"
        case .sleep:
            "bed bedtime ngu di ngu"
        case .bath, .brushTeeth:
            "clean hygiene tam rua danh rang ve sinh"
        case .homework, .morningStudy, .afternoonStudy, .weekendStudy:
            "learn study hoc bai tap sang chieu cuoi tuan"
        case .reading:
            "book read doc sach truyen"
        case .musicPractice:
            "music piano guitar nhac dan"
        case .testPractice:
            "test exam practice kiem tra luyen de lam de"
        case .learningGames:
            "learn game math vietnamese english hoc toan tieng viet anh luyen tap"
        case .exercise:
            "sport run the duc chay bo van dong"
        case .makeBed, .cleanRoom, .washDishes:
            "chore clean don giuong phong rua bat"
        case .gameTime, .tvTime, .outdoorPlay, .art:
            "play fun game tv youtube ngoai troi ve sang tao"
        case .custom:
            "custom tu tao khac"
        }
    }
}
