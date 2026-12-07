/* M2 parity test: cùng input -> endpoint MỚI (oci-server) phải cho output tương đương
 * endpoint CŨ chạy qua Firebase emulator (functions).
 *
 * Chạy:
 *   OLD_BASE=http://127.0.0.1:5001/kid-focus-app/asia-southeast1 \
 *   NEW_BASE=http://127.0.0.1:18080/api \
 *   AUTH_EMULATOR=127.0.0.1:9099 \
 *   RC_SECRET_FILE=../functions/.env \
 *   node oci-server/test/parity.js
 *
 * Lưu ý: happy-path AI (gọi OpenRouter thật) cố ý KHÔNG chạy ở parity để không tốn credit;
 * các path lỗi/quota/validation được đối chiếu đầy đủ.
 */
const fs = require("node:fs");

const OLD_BASE = process.env.OLD_BASE;
const NEW_BASE = process.env.NEW_BASE;
const AUTH_EMULATOR = process.env.AUTH_EMULATOR || "127.0.0.1:9099";

if (!OLD_BASE || !NEW_BASE) {
  console.error("Thiếu OLD_BASE / NEW_BASE");
  process.exit(2);
}

function rcSecret() {
  const file = process.env.RC_SECRET_FILE || path.join(__dirname, "../../functions/.env");
  const line = fs.readFileSync(file, "utf8").split(/\r?\n/).find((l) => l.startsWith("REVENUECAT_WEBHOOK_AUTH="));
  return line ? line.slice("REVENUECAT_WEBHOOK_AUTH=".length).trim() : "";
}

// Old side: gọi đúng functions CŨ in-process qua old-call.js (đúng wrapper onCall của
// firebase-functions: tự verify ID token + App Check). Firestore/Auth qua emulator.
// (HTTP của functions emulator không dùng được cho case App Check-gated vì emulator
// không mint được App Check token; gate App Check đã verify riêng ở M1.)
const { execFileSync } = require("node:child_process");
const path = require("node:path");
async function callOld(base, fn, data, token) {
  const args = [path.join(__dirname, "old-call.js"), fn, JSON.stringify(data || {})];
  if (token) args.push(token);
  const out = execFileSync(process.execPath, args, {
    env: { ...process.env, ENFORCE_APP_CHECK: "false" },
    encoding: "utf8",
  });
  const m = out.match(/OUT (\d+) (.*)/s);
  if (!m) return { status: 500, body: { raw: out.slice(-500) } };
  let json;
  try { json = JSON.parse(m[2]); } catch { json = { raw: m[2] }; }
  return { status: Number(m[1]), body: json };
}
// New side = REST thuần: body chính là data (server tự wrap thành {data})
async function callNew(base, fn, data, token) {
  return call(base, fn, data, token);
}
async function call(base, fn, bodyObj, token) {
  const headers = { "Content-Type": "application/json" };
  if (token) headers.Authorization = `Bearer ${token}`;
  const resp = await fetch(`${base}/${fn}`, { method: "POST", headers, body: JSON.stringify(bodyObj) });
  const text = await resp.text();
  let json;
  try { json = JSON.parse(text); } catch { json = { raw: text }; }
  return { status: resp.status, body: json };
}

async function signUp(email) {
  const resp = await fetch(`http://${AUTH_EMULATOR}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=parity`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email, password: "Parity12345!", returnSecureToken: true }),
  });
  const data = await resp.json();
  return { idToken: data.idToken, localId: data.localId };
}

// Normalize giá trị phụ thuộc từng phía (uid, guest hash) để so sánh được.
function normalize(value, masks) {
  let s = JSON.stringify(value);
  for (const m of masks) s = s.split(m).join("<MASK>");
  return JSON.parse(s);
}

const results = [];
function check(name, oldR, newR, masks) {
  const o = normalize(oldR, masks);
  const n = normalize(newR, masks);
  const same = JSON.stringify(o) === JSON.stringify(n);
  results.push({ name, same, old: o, new: n });
  console.log(`${same ? "PASS" : "FAIL"}  ${name}`);
  if (!same) {
    console.log("  old:", JSON.stringify(o));
    console.log("  new:", JSON.stringify(n));
  }
}

async function main() {
  const oldUser = await signUp("parity-old@kidfocus.local");
  const newUser = await signUp("parity-new@kidfocus.local");
  const masks = [oldUser.localId, newUser.localId, "parity-guest-0001-old", "parity-guest-0001-new"];
  const secret = rcSecret();

  const guestOld = "parity-guest-0001-old";
  const guestNew = "parity-guest-0001-new";
  const endpoint = "https://push.example.com/sub/parity";

  // 1. getAiConfig guest (không cần auth)
  check("getAiConfig guest",
    await callOld(OLD_BASE, "getAiConfig", { guestId: guestOld }),
    await callNew(NEW_BASE, "getAiConfig", { guestId: guestNew }), masks);

  // 2. getAiConfig authed
  check("getAiConfig authed",
    await callOld(OLD_BASE, "getAiConfig", {}, oldUser.idToken),
    await callNew(NEW_BASE, "getAiConfig", {}, newUser.idToken), masks);

  // 3. aiChat: guestId sai -> GUEST_ID_REQUIRED
  check("aiChat bad guestId",
    await callOld(OLD_BASE, "aiChat", { messages: [{ role: "user", content: "hi" }], requestId: "r1", guestId: "x" }),
    await callNew(NEW_BASE, "aiChat", { messages: [{ role: "user", content: "hi" }], requestId: "r1", guestId: "x" }), masks);

  // 4. aiChat authed nhưng thiếu requestId -> REQUEST_ID_REQUIRED
  check("aiChat missing requestId",
    await callOld(OLD_BASE, "aiChat", { messages: [{ role: "user", content: "1+1=?" }] }, oldUser.idToken),
    await callNew(NEW_BASE, "aiChat", { messages: [{ role: "user", content: "1+1=?" }] }, newUser.idToken), masks);

  // 5. aiChat authed, model premium khi free -> PREMIUM_REQUIRED (trước quota, không gọi OpenRouter)
  check("aiChat premium required",
    await callOld(OLD_BASE, "aiChat", { messages: [{ role: "user", content: "1+1=?" }], requestId: "r-prem", modelId: "openai/gpt-5-mini" }, oldUser.idToken),
    await callNew(NEW_BASE, "aiChat", { messages: [{ role: "user", content: "1+1=?" }], requestId: "r-prem", modelId: "openai/gpt-5-mini" }, newUser.idToken), masks);

  // 6. aiSchedule input sai -> INVALID_SCHEDULE_INPUT
  check("aiSchedule invalid input",
    await callOld(OLD_BASE, "aiSchedule", { requestId: "abc" }, oldUser.idToken),
    await callNew(NEW_BASE, "aiSchedule", { requestId: "abc" }, newUser.idToken), masks);

  // 7. aiSchedule hợp lệ nhưng schedule đang tắt (default config) -> AI_SCHEDULE_DISABLED
  const schedInput = { requestId: "r-sched-1", text: "Thứ 5 học toán 1 tiếng", ageBand: "4-5", today: "2026-12-07", locale: "vi" };
  check("aiSchedule disabled",
    await callOld(OLD_BASE, "aiSchedule", schedInput, oldUser.idToken),
    await callNew(NEW_BASE, "aiSchedule", schedInput, newUser.idToken), masks);

  // 8. claimEarlyAccess khi đang đóng -> EARLY_ACCESS_CLOSED
  check("claimEarlyAccess closed",
    await callOld(OLD_BASE, "claimEarlyAccess", {}, oldUser.idToken),
    await callNew(NEW_BASE, "claimEarlyAccess", {}, newUser.idToken), masks);

  // 9. registerPushSubscription
  check("registerPushSubscription",
    await callOld(OLD_BASE, "registerPushSubscription", { endpoint, keys: { p256dh: "k", auth: "a" } }, oldUser.idToken),
    await callNew(NEW_BASE, "registerPushSubscription", { endpoint, keys: { p256dh: "k", auth: "a" } }, newUser.idToken), masks);

  // 10. registerPushSubscription endpoint sai -> invalid-argument
  check("registerPushSubscription bad endpoint",
    await callOld(OLD_BASE, "registerPushSubscription", { endpoint: "http://x", keys: { p256dh: "k", auth: "a" } }, oldUser.idToken),
    await callNew(NEW_BASE, "registerPushSubscription", { endpoint: "http://x", keys: { p256dh: "k", auth: "a" } }, newUser.idToken), masks);

  // 11. unregisterPushSubscription
  check("unregisterPushSubscription",
    await callOld(OLD_BASE, "unregisterPushSubscription", { endpoint }, oldUser.idToken),
    await callNew(NEW_BASE, "unregisterPushSubscription", { endpoint }, newUser.idToken), masks);

  // 12-15. revenueCatWebhook (raw body, không phải envelope callable)
  const rcCases = [
    ["no auth", undefined, { event: { type: "INITIAL_PURCHASE", app_user_id: "u1" } }],
    ["wrong auth", "Bearer wrong", { event: { type: "INITIAL_PURCHASE", app_user_id: "u1" } }],
    ["anonymous ignored", secret, { event: { type: "INITIAL_PURCHASE", app_user_id: "$RCAnonymousID:abc" } }],
    ["real event ok", secret, { event: { type: "INITIAL_PURCHASE", app_user_id: "parity-rc-user", entitlement_ids: ["premium"], expiration_at_ms: Date.now() + 86400000, product_id: "premium_yearly" } }],
    ["expired -> inactive", secret, { event: { type: "EXPIRATION", app_user_id: "parity-rc-user", entitlement_ids: ["premium"], expiration_at_ms: Date.now() - 1000, product_id: "premium_yearly" } }],
  ];
  for (const [name, auth, event] of rcCases) {
    const headers = { "Content-Type": "application/json" };
    if (auth) headers.Authorization = auth;
    const oldR = await fetch(`${OLD_BASE}/revenueCatWebhook`, { method: "POST", headers, body: JSON.stringify(event) }).then(async (r) => ({ status: r.status, body: { raw: await r.text() } }));
    const newR = await fetch(`${NEW_BASE}/revenueCatWebhook`, { method: "POST", headers, body: JSON.stringify(event) }).then(async (r) => ({ status: r.status, body: { raw: await r.text() } }));
    check(`revenueCatWebhook ${name}`, oldR, newR, masks);
  }

  // 16. sendRoutineReminders sweep: cũ = chạy trực tiếp functions/push.js (onSchedule wrapper),
  // mới = POST /internal/sendRoutineReminders. Cả hai cùng quét Firestore emulator.
  {
    const out = execFileSync(process.execPath, [path.join(__dirname, "old-sweep.js")], {
      cwd: path.join(__dirname, "../../functions"),
      env: { ...process.env, ENABLE_SCHEDULED_REMINDERS: "true" },
      encoding: "utf8",
    });
    const m = out.match(/STATUS (\d+)/);
    const oldR = { status: m ? Number(m[1]) : 500, body: { raw: "" } };
    const newR = await callNew(NEW_BASE.replace(/\/api$/, ""), "internal/sendRoutineReminders", {});
    check("sendRoutineReminders sweep", oldR, newR, masks);
  }

  // 17. deleteAccount — chạy CUỐI vì sẽ xóa user
  check("deleteAccount",
    await callOld(OLD_BASE, "deleteAccount", {}, oldUser.idToken),
    await callNew(NEW_BASE, "deleteAccount", {}, newUser.idToken), masks);

  const failed = results.filter((r) => !r.same);
  console.log(`\n${results.length - failed.length}/${results.length} parity cases PASS`);
  process.exit(failed.length ? 1 : 0);
}

main().catch((e) => { console.error(e); process.exit(2); });
