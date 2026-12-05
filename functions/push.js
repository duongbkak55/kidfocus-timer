/* R4 step 2 — Web Push nhắc việc hằng ngày.
 * - registerPushSubscription (onCall): web app lưu subscription vào users/{uid}/pushSubscriptions/{id}.
 * - sendRoutineReminders (onSchedule, 15 phút/lần): quét subscription, tôn trọng
 *   remindersEnabled + khung giờ yên tĩnh (reminderQuietStart/EndMinute) trong sync/settings,
 *   gửi push cho các routine sắp tới hạn trong ngày. Idempotent qua remindersSent/{key}.
 * VAPID keys chỉ đọc từ secret (VAPID_PUBLIC_KEY/VAPID_PRIVATE_KEY) — không bao giờ commit.
 * KHÔNG deploy production trong R4; xem lệnh deploy ở báo cáo.
 */
const { createHash } = require("node:crypto");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { getFirestore } = require("firebase-admin/firestore");
const webpush = require("web-push");

// R5: VAPID keys come from runtime env (functions/.env at deploy time, gitignored).
// Secret Manager needs billing on this project, so plain env is used instead.
const vapidPublicKey = { value: () => process.env.VAPID_PUBLIC_KEY || "" };
const vapidPrivateKey = { value: () => process.env.VAPID_PRIVATE_KEY || "" };

const REGION = "asia-southeast1";
const TIME_ZONE = "Asia/Ho_Chi_Minh";
const SCHEMA_VERSION = 2;

function db() { return getFirestore(); }

/* ---------- pure helpers (unit-tested) ---------- */

/** Quiet hours support overnight windows, e.g. 20:00–07:00 => (1200, 420). */
function inQuietHours(minuteOfDay, startMin, endMin) {
  const m = ((minuteOfDay % 1440) + 1440) % 1440;
  const s = ((startMin % 1440) + 1440) % 1440;
  const e = ((endMin % 1440) + 1440) % 1440;
  if (s === e) return false;
  return s < e ? m >= s && m < e : m >= s || m < e;
}

/** True when `now` is inside [deadline - remindBefore, deadline + grace]. */
function isReminderWindow(nowMin, deadlineMin, remindBeforeMin, graceMin = 30) {
  const from = deadlineMin - remindBeforeMin;
  const to = deadlineMin + graceMin;
  return nowMin >= from && nowMin <= to;
}

function subscriptionId(endpoint) {
  return createHash("sha256").update(String(endpoint)).digest("hex").slice(0, 32);
}

function occurrenceKey(routineId, dateISO) {
  return `${routineId}_${dateISO}`;
}

function dateISOInZone(now, timeZone) {
  return new Intl.DateTimeFormat("en-CA", { timeZone, year: "numeric", month: "2-digit", day: "2-digit" }).format(now);
}

function minuteOfDayInZone(now, timeZone) {
  const parts = new Intl.DateTimeFormat("en-GB", { timeZone, hour: "2-digit", minute: "2-digit", hour12: false }).formatToParts(now);
  const h = Number(parts.find((p) => p.type === "hour").value);
  const m = Number(parts.find((p) => p.type === "minute").value);
  return h * 60 + m;
}

/** ISO day bit (Mon=bit0..Sun=bit6) matching repeatDaysMask in sync-v2. */
function isoDayBit(dateISO) {
  const jsDay = new Date(dateISO + "T00:00:00Z").getUTCDay(); // 0=Sun..6=Sat
  const iso = jsDay === 0 ? 7 : jsDay;
  return 1 << (iso - 1);
}

/* ---------- callable: web app registers its push subscription ---------- */

exports.registerPushSubscription = onCall(
  { region: REGION, maxInstances: 2 },
  async (request) => {
    const uid = request.auth && request.auth.uid;
    if (!uid) throw new HttpsError("unauthenticated", "SIGN_IN_REQUIRED");
    const data = request.data || {};
    const endpoint = typeof data.endpoint === "string" ? data.endpoint : "";
    const keys = data.keys || {};
    if (!/^https:\/\//.test(endpoint) || !keys.p256dh || !keys.auth)
      throw new HttpsError("invalid-argument", "endpoint/keys không hợp lệ");
    const id = subscriptionId(endpoint);
    await db().doc(`users/${uid}/pushSubscriptions/${id}`).set(
      { endpoint, keys: { p256dh: String(keys.p256dh), auth: String(keys.auth) }, updatedAtMillis: Date.now(), schemaVersion: SCHEMA_VERSION },
      { merge: true },
    );
    return { ok: true, id };
  },
);

exports.unregisterPushSubscription = onCall(
  { region: REGION, maxInstances: 2 },
  async (request) => {
    const uid = request.auth && request.auth.uid;
    if (!uid) throw new HttpsError("unauthenticated", "SIGN_IN_REQUIRED");
    const endpoint = request.data && request.data.endpoint;
    if (!endpoint) throw new HttpsError("invalid-argument", "thiếu endpoint");
    await db().doc(`users/${uid}/pushSubscriptions/${subscriptionId(endpoint)}`).delete();
    return { ok: true };
  },
);

/* ---------- scheduled: send due routine reminders ---------- */

// R5: the scheduled sender needs Cloud Scheduler, a billing-gated API on this project.
// Register it only when explicitly enabled via env, so deploys work without billing.
if (process.env.ENABLE_SCHEDULED_REMINDERS === "true")
exports.sendRoutineReminders = onSchedule(
  { schedule: "every 15 minutes", timeZone: TIME_ZONE, region: REGION },
  async () => {
    const pub = vapidPublicKey.value();
    const priv = vapidPrivateKey.value();
    if (!pub || !priv) {
      console.warn("VAPID keys chưa được set — bỏ qua chu kỳ này.");
      return;
    }
    webpush.setVapidDetails("mailto:hello@kidfocus.web.app", pub, priv);
    const now = new Date();
    const dateISO = dateISOInZone(now, TIME_ZONE);
    const nowMin = minuteOfDayInZone(now, TIME_ZONE);
    const subs = await db().collectionGroup("pushSubscriptions").get();
    let sent = 0;
    for (const sub of subs.docs) {
      const uid = sub.ref.parent.parent.id;
      try {
        const settingsSnap = await db().doc(`users/${uid}/sync/settings`).get();
        const s = settingsSnap.exists() ? settingsSnap.data() : {};
        const remindersEnabled = s.remindersEnabled !== false;
        const quietStart = Number.isInteger(s.reminderQuietStartMinute) ? s.reminderQuietStartMinute : 1200; // 20:00
        const quietEnd = Number.isInteger(s.reminderQuietEndMinute) ? s.reminderQuietEndMinute : 420; // 07:00
        if (!remindersEnabled) continue;
        if (inQuietHours(nowMin, quietStart, quietEnd)) continue;
        const routines = await db().collection(`users/${uid}/routines`).where("enabled", "==", true).where("deleted", "==", false).get();
        for (const routine of routines.docs) {
          const r = routine.data();
          if (!r || typeof r.repeatDaysMask !== "number" || (r.repeatDaysMask & isoDayBit(dateISO)) === 0) continue;
          const deadlineMin = Number(r.deadlineMinutes) || 0;
          const remindBefore = Number.isInteger(r.reminderMinutesBefore) ? r.reminderMinutesBefore : 15;
          if (!isReminderWindow(nowMin, deadlineMin, remindBefore)) continue;
          const key = occurrenceKey(routine.id, dateISO);
          const sentRef = db().doc(`users/${uid}/remindersSent/${key}`);
          const already = await sentRef.get();
          if (already.exists()) continue;
          const payload = JSON.stringify({
            title: `${r.emoji || "⏰"} ${r.title || "Việc hằng ngày"}`,
            body: `Đến giờ ${String(Math.floor(deadlineMin / 60)).padStart(2, "0")}:${String(deadlineMin % 60).padStart(2, "0")} rồi — cùng con làm nhé!`,
            url: "/app/",
            tag: `routine-${key}`,
          });
          await db().runTransaction(async (tx) => {
            const fresh = await tx.get(sentRef);
            if (fresh.exists()) return;
            tx.set(sentRef, { sentAtMillis: Date.now(), schemaVersion: SCHEMA_VERSION });
            tx.set(db().doc(`users/${uid}/pushLog/${key}_${sub.id}`), { at: Date.now(), ok: true });
          });
          try {
            await webpush.sendNotification({ endpoint: sub.data().endpoint, keys: sub.data().keys }, payload, { TTL: 3600 });
            sent += 1;
          } catch (error) {
            if (error.statusCode === 404 || error.statusCode === 410) {
              await sub.ref.delete(); // stale subscription
            } else {
              console.error("push failed", uid, sub.id, error.statusCode || error.message);
            }
          }
        }
      } catch (error) {
        console.error("reminder scan failed for", uid, error.message);
      }
    }
    console.log(`sendRoutineReminders: ${sent} push sent, ${subs.size} subscriptions scanned`);
  },
);

module.exports._test = {
  inQuietHours,
  isReminderWindow,
  subscriptionId,
  occurrenceKey,
  dateISOInZone,
  minuteOfDayInZone,
  isoDayBit,
};
