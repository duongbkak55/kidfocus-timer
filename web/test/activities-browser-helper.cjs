const { test } = require("node:test");
const assert = require("node:assert/strict");
const http = require("node:http");
const fs = require("node:fs");
const path = require("node:path");
const { chromium } = require("playwright-core");

// Browser regression tests use GuestStore only; every non-local request is blocked.
async function fixture(t, width = 390, seedActivity = false) {
  const executablePath = process.env.CHROMIUM_PATH || "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser";
  assert(fs.existsSync(executablePath), "CHROMIUM_PATH must point to installed Chromium; these tests must run, not skip");
  const { GuestStore, GUEST_DATA_KEY, GUEST_MODE_KEY } = await import("../app/src/guest-store.mjs");
  const values = new Map();
  const storage = { getItem: key => values.get(key) ?? null, setItem: (key, value) => values.set(key, value) };
  const store = new GuestStore(storage);
  for (const [id, name] of [[101, "QA Reading"], [102, "QA Drawing"]]) {
    await store.write("tasks", { id, taskType: "CUSTOM", name, emoji: "⭐", hour: 16,
      minute: 0, daysOfWeek: "1,2,3,4,5,6,7", focusDurationMinutes: 5,
      breakDurationMinutes: 5, enabled: true, isCustom: true, childProfileId: "guest-child" });
  }
  if (seedActivity) {
    await store.write("routines", { id: 101, title: "QA Reading", emoji: "⭐", deadlineMinutes: 960,
      repeatDaysMask: 127, reminderMinutesBefore: 10, linkedTimerMinutes: null, enabled: true, childProfileId: "guest-child" });
    await store.write("routines", { id: 103, title: "QA Brush teeth", emoji: "🪥", deadlineMinutes: 1200,
      repeatDaysMask: 127, reminderMinutesBefore: 0, linkedTimerMinutes: null, enabled: true, childProfileId: "guest-child" });
  }
  const dist = path.resolve(__dirname, "../dist");
  const server = http.createServer((request, response) => {
    const route = new URL(request.url, "http://127.0.0.1").pathname;
    if (route === "/app/firebase-config.json") { response.writeHead(404).end(); return; }
    const file = path.resolve(dist, "." + (route.endsWith("/") ? route + "index.html" : route));
    if (!file.startsWith(dist + path.sep)) { response.writeHead(403).end(); return; }
    fs.readFile(file, (error, bytes) => {
      if (error) { response.writeHead(404).end(); return; }
      response.setHeader("Content-Type", ({ ".html": "text/html", ".js": "text/javascript", ".css": "text/css" })[path.extname(file)] || "application/octet-stream");
      response.end(bytes);
    });
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const browser = await chromium.launch({ executablePath, headless: true });
  t.after(() => browser.close());
  const page = await browser.newPage({ viewport: { width, height: 844 } });
  page.setDefaultTimeout(15000);
  const origin = `http://127.0.0.1:${server.address().port}`;
  await page.route("**/*", route => route.request().url().startsWith(origin + "/") ? route.continue() : route.abort());
  await page.addInitScript(({ key, mode, data }) => {
    localStorage.setItem(key, data);
    localStorage.setItem(mode, "yes");
    const realNow = Date.now;
    window.__qaOffset = 0;
    Date.now = () => realNow() + window.__qaOffset;
  }, { key: GUEST_DATA_KEY, mode: GUEST_MODE_KEY, data: storage.getItem(GUEST_DATA_KEY) });
  const errors = [];
  page.on("pageerror", error => errors.push(error.message));
  await page.goto(origin + "/app/");
  await page.getByRole("heading", { name: "Việc của con hôm nay" }).waitFor();
  const nav = async name => page.locator(width >= 600 ? ".side-links" : ".bottom-nav").getByRole("button", { name, exact: true }).click();
  const start = async name => page.locator(".timeline-item").filter({ hasText: name }).getByRole("button", { name: /Bắt đầu tập trung|Quay lại phiên tập trung|Làm thêm lần nữa/ }).click();
  const advance = async seconds => {
    await page.evaluate(value => { window.__qaOffset += value * 1000; }, seconds);
    await page.waitForFunction(() => !document.querySelector(".timer") || !document.querySelector(".timer").textContent.includes("05:00"));
  };
  const sessions = async () => page.evaluate(key => Object.values(JSON.parse(localStorage.getItem(key)).docs.sessions), GUEST_DATA_KEY);
  t.after(() => assert.deepEqual(errors, [], "no uncaught UI errors"));
  return { page, nav, start, advance, sessions, key: GUEST_DATA_KEY };
}

module.exports = { fixture };
