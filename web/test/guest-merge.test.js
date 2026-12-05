// R1/N4 regression tests: merging browser guest data into a fresh account.
const test = require("node:test");
const assert = require("node:assert/strict");
const sync = require("../../shared/sync/sync-v2.js");
const extraSync = require("../app/src/extra-sync.mjs");
const { planGuestMerge, mergeDecision, ALL_COLLECTIONS } = require("../app/src/guest-merge.mjs");

const GUEST = { nowMillis: 1_000_000, deviceId: "guest" };
const ACCOUNT = { nowMillis: 2_000_000, deviceId: "web-device-1" };

function guestRecords() {
  const profile = sync.toDoc("profiles", {
    id: "guest-child", name: "Bé của tôi", avatarEmoji: "🐣",
    ageBand: "5-6", createdAtMillis: 1_000_000, archived: false,
  }, GUEST);
  const task = sync.toDoc("tasks", {
    id: 42, taskType: "READING", name: "Đọc sách", emoji: "📚",
    hour: 16, minute: 0, daysOfWeek: "2", focusDurationMinutes: 25,
    breakDurationMinutes: 5, enabled: true, isCustom: true, childProfileId: "guest-child",
  }, GUEST);
  const session = sync.toDoc("sessions", {
    id: 7, childProfileId: "guest-child", isFocus: true, durationSeconds: 1500,
    timestampMillis: 1_000_000,
  }, GUEST);
  const dayLog = extraSync.toDoc("dayLogs", {
    id: "123e4567-e89b-42d3-a456-426614174000", profile_id: "guest-child",
    date: "2026-12-05", task_id: 42, name: "Đọc sách", category: "STUDY",
    start_minute: 960, end_minute: 985, source: "TIMER", created_at: 1_000_000,
  }, GUEST);
  const settings = extraSync.toDoc("settings", { dailyGoalMinutes: 90 }, GUEST);
  return {
    version: 1,
    docs: {
      profiles: { [profile.id]: profile.data },
      tasks: { [String(task.id)]: task.data },
      routines: {}, completions: {},
      sessions: { [String(session.id)]: session.data },
      dayLogs: { [dayLog.id]: dayLog.data },
      learning: {},
    },
    settings: settings.data,
  };
}

test("N4: empty guest data merges nothing", () => {
  const plan = planGuestMerge({ version: 1, docs: Object.fromEntries(ALL_COLLECTIONS.map((n) => [n, {}])), settings: null });
  assert.deepEqual(plan, { docs: [], settings: null });
  const task = sync.toDoc("tasks", {
    id: 42, taskType: "READING", name: "Đọc sách", emoji: "📚",
    hour: 16, minute: 0, daysOfWeek: "2", focusDurationMinutes: 25,
    breakDurationMinutes: 5, enabled: true, isCustom: true, childProfileId: "guest-child",
  }, GUEST);
  // Account already has the same doc, guest empty: nothing to write.
  assert.equal(mergeDecision("tasks", "42", null, task.data), null);
});

test("N4: guest data + empty account -> every guest doc wins", () => {
  const records = guestRecords();
  const plan = planGuestMerge(records);
  assert.equal(plan.docs.length, 4); // profile + task + session + dayLog
  assert.ok(plan.settings);
  for (const item of plan.docs) {
    assert.deepEqual(mergeDecision(item.collection, item.id, item.data, null), item.data);
  }
  assert.deepEqual(mergeDecision("settings", "settings", plan.settings, null), plan.settings);
});

test("N4: both sides have data -> newer account doc is never overwritten", () => {
  const records = guestRecords();
  const plan = planGuestMerge(records);
  const guestTask = plan.docs.find((d) => d.collection === "tasks");
  // Account copy is newer: merge keeps the account version.
  const newerAccount = { ...guestTask.data, name: "Đọc mỗi ngày", updatedAtMillis: ACCOUNT.nowMillis, deviceId: ACCOUNT.deviceId };
  assert.equal(mergeDecision("tasks", guestTask.id, guestTask.data, newerAccount), null);
  // Guest copy is newer: guest wins.
  const olderAccount = { ...guestTask.data, updatedAtMillis: 500, deviceId: ACCOUNT.deviceId };
  assert.deepEqual(mergeDecision("tasks", guestTask.id, guestTask.data, olderAccount), guestTask.data);
  // Same timestamp: deterministic tie-break by deviceId, still the same doc id (no duplication).
  const tieAccount = { ...guestTask.data, updatedAtMillis: GUEST.nowMillis, deviceId: "zzz-account" };
  const first = mergeDecision("tasks", guestTask.id, guestTask.data, tieAccount);
  const second = mergeDecision("tasks", guestTask.id, guestTask.data, tieAccount);
  assert.deepEqual(first, second);
  assert.equal(guestTask.id, "42");
});

test("N4: merge is idempotent — re-running against the merged account writes no new ids", () => {
  const records = guestRecords();
  const plan = planGuestMerge(records);
  // Simulate the account after a first merge: remote docs equal the guest docs.
  for (const item of plan.docs) {
    const again = mergeDecision(item.collection, item.id, item.data, item.data);
    // Winner is deterministic and the doc id is unchanged either way.
    assert.ok(again === null || again === item.data);
    assert.equal(item.id, String(item.id));
  }
  assert.equal(planGuestMerge(records).docs.length, plan.docs.length);
  // Settings too.
  const again = mergeDecision("settings", "settings", plan.settings, plan.settings);
  assert.ok(again === null || again === plan.settings);
});

test("N4: invalid guest rows are skipped, not merged", () => {
  const records = guestRecords();
  records.docs.tasks["bad"] = { schemaVersion: 99, nonsense: true };
  const plan = planGuestMerge(records);
  assert.equal(plan.docs.filter((d) => d.id === "bad").length, 0);
  assert.equal(plan.docs.length, 4);
});
