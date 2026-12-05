// R1 Bước 3: every Firestore doc family carries schemaVersion, and both platforms
// pin the same constant.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const sync = require("../../shared/sync/sync-v2.js");
const extraSync = require("../app/src/extra-sync.mjs");

const REPO_ROOT = path.resolve(__dirname, "..", "..");
const read = (p) => fs.readFileSync(path.join(REPO_ROOT, p), "utf8");

test("schemaVersion=2 is pinned on web reference, Android cloud model and all doc families", () => {
  assert.equal(sync.SCHEMA_VERSION, 2);
  const model = read("app/src/main/java/com/kidfocus/timer/data/cloud/SyncV2Model.kt");
  assert.match(model, /SCHEMA_VERSION\s*=\s*2/);
  // Android writes schemaVersion on dayLogs too (previously missing).
  const dayLogCloud = read("app/src/main/java/com/kidfocus/timer/data/daylog/DayLogCloud.kt");
  assert.match(dayLogCloud, /"schemaVersion" to SyncV2Model\.SCHEMA_VERSION/);

  const ctx = { nowMillis: 1000, deviceId: "t" };
  const task = sync.toDoc("tasks", {
    id: 1, taskType: "READING", name: "Đọc", emoji: "📚", hour: 8, minute: 0,
    daysOfWeek: "2", focusDurationMinutes: 25, breakDurationMinutes: 5,
    enabled: true, isCustom: true, childProfileId: "p",
  }, ctx);
  assert.equal(task.data.schemaVersion, 2);
  const settings = extraSync.toDoc("settings", {}, ctx);
  assert.equal(settings.data.schemaVersion, 2);
  const dayLog = extraSync.toDoc("dayLogs", {
    id: "123e4567-e89b-42d3-a456-426614174000", profile_id: "p", date: "2026-12-05",
    name: "Đọc", category: "STUDY", start_minute: 480, source: "MANUAL", created_at: 1000,
  }, ctx);
  assert.equal(dayLog.data.schemaVersion, 2);
  const learning = extraSync.toDoc("learning", { profileId: "p", stats: {}, review: [] }, ctx);
  assert.equal(learning.data.schemaVersion, 2);
});

test("R4 reminder settings keys survive parseSettings with defaults (migration-safe)", () => {
  const parsed = sync.parseSettings({});
  assert.equal(parsed.remindersEnabled, true);
  assert.equal(parsed.reminderQuietStartMinute, 1200);
  assert.equal(parsed.reminderQuietEndMinute, 420);
  const custom = sync.parseSettings({ remindersEnabled: false, reminderQuietStartMinute: 1320, reminderQuietEndMinute: 480 });
  assert.equal(custom.remindersEnabled, false);
  assert.equal(custom.reminderQuietStartMinute, 1320);
  assert.equal(custom.reminderQuietEndMinute, 480);
  // Out-of-range quiet minutes are clamped into the day.
  assert.equal(sync.parseSettings({ reminderQuietStartMinute: 99999 }).reminderQuietStartMinute, 1439);
});
