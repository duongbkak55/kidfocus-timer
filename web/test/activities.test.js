const { test } = require("node:test");
const assert = require("node:assert/strict");
const task = { id: 7, name: "Music practice", taskType: "MUSIC_PRACTICE", emoji: "🎵", hour: 21, minute: 20,
  daysOfWeek: "1,2,3,4,5,6,7", focusDurationMinutes: 25, breakDurationMinutes: 5, childProfileId: "guest-child", enabled: true };
const routine = { id: 7, title: "Music practice", emoji: "🎵", deadlineMinutes: 1280, repeatDaysMask: 127,
  linkedTimerMinutes: null, reminderMinutesBefore: 10, childProfileId: "guest-child", enabled: true };
test("activity adapter keeps legacy namespaces separate and sorts by time", async () => {
  const { activities, focusEntity } = await import("../app/src/activities.mjs");
  const items = activities({ tasks: [{ entity: task }], routines: [{ entity: routine }] }, "guest-child");
  assert.equal(items.length, 2); assert.notEqual(items[0].key, items[1].key);
  assert.notEqual(focusEntity(items[0]).id, focusEntity(items[1]).id);
});
test("duplicate candidates require exact days, time, profile and compatible duration", async () => {
  const { activity, duplicatePairs } = await import("../app/src/activities.mjs");
  assert.equal(duplicatePairs([activity("tasks", task), activity("routines", { ...routine, title: "  MUSIC   practice " })]).length, 1);
  for (const change of [{ deadlineMinutes: 1260 }, { repeatDaysMask: 31 }, { linkedTimerMinutes: 30 }, { childProfileId: "other" }, { enabled: false }])
    assert.equal(duplicatePairs([activity("tasks", task), activity("routines", { ...routine, ...change })]).length, 0);
});
test("routine occurrence cannot affect task with the same legacy ID", async () => {
  const { activity, matchesOccurrence } = await import("../app/src/activities.mjs");
  const e = { task_id: 7, profile_id: "guest-child", date: "2026-10-22", category: "ROUTINE" };
  assert(matchesOccurrence(activity("routines", routine), e, e.date));
  assert(!matchesOccurrence(activity("tasks", task), e, e.date));
  assert(!matchesOccurrence(activity("routines", routine), { ...e, deleted: true }, e.date));
  assert(!matchesOccurrence(activity("routines", routine), e, "2026-10-23"));
});
test("converting a timed activity commits once, disables original and keeps all history", async () => {
  const { GuestStore, GUEST_DATA_KEY } = await import("../app/src/guest-store.mjs");
  const values = new Map(); let writes = 0, fail = false;
  const storage = { getItem: key => values.get(key) ?? null, setItem: (key, value) => { if (fail) throw Error("full"); writes++; values.set(key, value); } };
  const store = new GuestStore(storage);
  await store.write("tasks", task);
  await store.write("sessions", { id: 99, taskId: "7", taskTitle: task.name, childProfileId: "guest-child", durationSeconds: 90, timestampMillis: Date.now(), isFocus: true, completed: false });
  const before = values.get(GUEST_DATA_KEY); fail = true;
  await assert.rejects(store.replaceTaskWithRoutine(task, { ...routine, id: 8 }));
  assert.equal(values.get(GUEST_DATA_KEY), before); assert.equal(store.state().tasks[0].entity.enabled, true);
  fail = false; const count = writes;
  await store.replaceTaskWithRoutine(task, { ...routine, id: 8 });
  assert.equal(writes, count + 1); assert.equal(store.state().tasks[0].entity.enabled, false);
  assert.equal(store.state().routines[0].entity.enabled, true); assert.equal(store.state().sessions.length, 1);
});

test("a stopped timer is recorded but not done until the child completes it", async () => {
  const { isFinishedEntry } = await import("../app/src/activities.mjs");
  assert.equal(isFinishedEntry({ source: "TIMER", end_minute: 1210 }), false);
  assert.equal(isFinishedEntry({ source: "TIMER_DONE", end_minute: 1210 }), true);
  assert.equal(isFinishedEntry({ source: "MANUAL", end_minute: 1210 }), true);
  assert.equal(isFinishedEntry({ source: "MANUAL", end_minute: null }), false);
  assert.equal(isFinishedEntry({ source: "TIMER_DONE", deleted: true }), false);
});
