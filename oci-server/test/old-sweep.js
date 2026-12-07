/* Parity helper: chạy đúng function sendRoutineReminders CŨ (functions/push.js)
 * trong process thường (onSchedule trả về http handler), với mock req/res.
 * In ra "STATUS <code>" để parity.js so sánh với endpoint mới.
 * Chạy với cwd = functions/ và env FIRESTORE_EMULATOR_HOST + ENABLE_SCHEDULED_REMINDERS=true.
 */
process.env.ENABLE_SCHEDULED_REMINDERS = "true";
const path = require("node:path");
const push = require(path.join(__dirname, "../../functions/push.js"));
const fn = push.sendRoutineReminders;
if (typeof fn !== "function") {
  console.log("STATUS 500 (sendRoutineReminders not exported)");
  process.exit(0);
}
const req = { header: () => undefined };
const res = {
  code: 200,
  status(c) { this.code = c; return this; },
  send() { console.log("STATUS " + this.code); },
};
Promise.resolve(fn(req, res)).catch((e) => console.log("STATUS 500 " + e.message));
