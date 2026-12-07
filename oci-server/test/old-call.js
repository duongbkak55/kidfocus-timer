/* Parity helper: gọi đúng function CŨ (functions/index.js) trong process thường,
 * qua đúng wrapper onCall của firebase-functions (tự verify ID token + App Check),
 * với mock req/res. Firestore/Auth đi qua emulator (FIRESTORE_EMULATOR_HOST /
 * FIREBASE_AUTH_EMULATOR_HOST trong env).
 *
 * Dùng thay cho HTTP của functions emulator ở các case App Check-gated vì emulator
 * không mint được App Check token; phần còn lại (Firestore, Auth, verify ID token)
 * vẫn qua emulator. In ra "OUT <status> <body>".
 *
 * Cách dùng: node old-call.js <fnName> '<jsonData>' [idToken]
 */
const path = require("node:path");
const fns = require(path.join(__dirname, "../../functions/index.js"));

async function main() {
  const [fnName, dataJson, token] = process.argv.slice(2);
  const fn = fns[fnName];
  if (typeof fn !== "function") {
    console.log(`OUT 500 {"error":"no such function ${fnName}"}`);
    return;
  }
  const headers = { "content-type": "application/json" };
  if (token) headers.authorization = `Bearer ${token}`;
  const req = {
    method: "POST",
    headers,
    header(name) { return this.headers[String(name).toLowerCase()]; },
    body: { data: JSON.parse(dataJson || "{}") },
  };
  const res = {
    statusCode: 200,
    on() {},
    setHeader() {},
    getHeader() { return undefined; },
    getHeaderNames() { return []; },
    removeHeader() {},
    write() {},
    end() {},
    status(c) { this.statusCode = c; return this; },
    json(o) { console.log(`OUT ${this.statusCode} ${JSON.stringify(o)}`); },
    send(b) { console.log(`OUT ${this.statusCode} ${typeof b === "object" ? JSON.stringify(b) : String(b)}`); },
  };
  await fn(req, res);
}
main().catch((e) => console.log(`OUT 500 ${JSON.stringify({ error: String(e && e.message) })}`));
