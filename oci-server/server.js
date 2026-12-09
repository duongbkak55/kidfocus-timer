/* KidFocus API server on OCI (M2).
 * Zero-drift port: mounts the ORIGINAL firebase-functions wrappers from
 * ../functions as Express handlers, so auth (ID token), App Check enforcement,
 * envelope ({result}/{error}) and all handler logic are byte-identical to the
 * Cloud Functions production behavior.
 *
 * REST mapping (M0): POST /api/<functionName>, body = callable `data`,
 * response = callable envelope. The adapter below wraps the body as {data}.
 *
 * sendRoutineReminders (was Cloud Scheduler) is exposed internally at
 * POST /internal/sendRoutineReminders, driven by a systemd timer (M2, enabled at M4).
 */
const fs = require("node:fs");
const path = require("node:path");

// Load env files if present (local runs); under docker compose, env_file injects these.
function loadEnvFile(file) {
  if (!fs.existsSync(file)) return;
  for (const line of fs.readFileSync(file, "utf8").split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith("#")) continue;
    const eq = trimmed.indexOf("=");
    if (eq <= 0) continue;
    const key = trimmed.slice(0, eq).trim();
    let value = trimmed.slice(eq + 1).trim();
    if ((value.startsWith('"') && value.endsWith('"')) || (value.startsWith("'") && value.endsWith("'"))) {
      value = value.slice(1, -1);
    }
    if (process.env[key] === undefined) process.env[key] = value;
  }
}
loadEnvFile(path.join(__dirname, ".env"));
loadEnvFile(path.join(__dirname, "secrets.env"));
// The reminder sweep must be exported by functions/push.js so we can mount it below.
process.env.ENABLE_SCHEDULED_REMINDERS = process.env.ENABLE_SCHEDULED_REMINDERS || "true";

const express = require("express");
// functions/index.js calls initializeApp() itself (uses GOOGLE_APPLICATION_CREDENTIALS when set).
const fns = require("./functions/index.js");
const { getFirestore } = require("firebase-admin/firestore");
const { getAppCheck } = require("firebase-admin/app-check");
const { interviewTts } = require("./interview-tts.js");
const bundledQuestionBank = path.join(__dirname, "interview-questions.json");
const interviewQuestions = require(fs.existsSync(bundledQuestionBank)
  ? bundledQuestionBank : "../shared/learning/www/interview-questions.json");

// Firestore client có thể ném unhandled rejection nội bộ khi thiếu credential —
// nuốt để server vẫn lên và /health báo adminReady:false thay vì crash.
process.on("unhandledRejection", (e) => {
  console.log("unhandledRejection (ignored):", e && e.code ? e.code : String(e && e.message).slice(0, 120));
});
process.on("uncaughtException", (e) => {
  console.log("uncaughtException (ignored):", e && e.code ? e.code : String(e && e.message).slice(0, 120));
});

let adminReady = false;
(async () => {
  try {
    await getFirestore().listCollections();
    adminReady = true;
    console.log("admin SDK: service account OK (Firestore probe passed)");
  } catch (e) {
    adminReady = false;
    console.log("admin SDK: service account MISSING/INVALID — adminReady=false, code:", e.code || e.message);
  }
})();

const app = express();
app.post("/api/interviewTts", express.json({ limit: "8kb" }), interviewTts(interviewQuestions, {
  verifyAppCheck: (token) => getAppCheck().verifyToken(token),
}));
app.use(express.json({ limit: "10mb" }));

app.get("/health", (req, res) => {
  res.json({ ok: true, service: "kidfocus-api", adminReady, ts: Date.now() });
});

// Callable adapter: REST body IS the callable `data`; the framework wrapper
// reads req.body.data, verifies the ID token and (when enforced) App Check itself.
function callable(fn) {
  return (req, res) => {
    const originalBody = req.body;
    req.body = { data: originalBody };
    return fn(req, res);
  };
}

app.post("/api/getAiConfig", callable(fns.getAiConfig));
app.post("/api/aiChat", callable(fns.aiChat));
app.post("/api/aiSchedule", callable(fns.aiSchedule));
app.post("/api/claimEarlyAccess", callable(fns.claimEarlyAccess));
app.post("/api/deleteAccount", callable(fns.deleteAccount));
app.post("/api/registerPushSubscription", callable(fns.registerPushSubscription));
app.post("/api/unregisterPushSubscription", callable(fns.unregisterPushSubscription));
// onRequest webhook: body is the raw RevenueCat event, Authorization header checked fail-closed.
app.post("/api/revenueCatWebhook", fns.revenueCatWebhook);

// Internal sweep (systemd timer target). Reachable only from the host because compose
// publishes 127.0.0.1:8080; inside the container the peer shows as the docker bridge
// gateway, so no IP guard is applied here — the host loopback bind is the protection.
app.post("/internal/sendRoutineReminders", (req, res, next) => fns.sendRoutineReminders(req, res, next));

app.use((req, res) => res.status(404).json({ error: { status: "NOT_FOUND", message: req.path } }));

const port = Number(process.env.PORT || 8080);
app.listen(port, () => console.log(`kidfocus-api listening on ${port}`));
