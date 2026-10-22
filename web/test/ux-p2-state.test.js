const { test } = require("node:test");
const assert = require("node:assert/strict");

async function fixture() {
  const { GuestStore, GUEST_DATA_KEY } = await import("../app/src/guest-store.mjs");
  const values = new Map(); let fail = false;
  const storage = { getItem: key => values.get(key) ?? null, setItem: (key, value) => { if (fail) throw Error("disk full"); values.set(key, value); } };
  const now = new Date(2026, 9, 23, 23, 55).getTime();
  const store = new GuestStore(storage, () => now);
  const task = { id: 7, taskType: "READING", name: "Read", emoji: "📚", hour: 16, minute: 0, daysOfWeek: "1,2,3,4,5,6,7", focusDurationMinutes: 25, breakDurationMinutes: 15, enabled: false, isCustom: false, childProfileId: "guest-child" };
  const run = { createdAt: now, logId: "00000000-0000-4000-8000-000000000001", task: { ...task, activityId: 7, activityKind: "tasks" } };
  const session = { id: 11, durationSeconds: 180, isFocus: true, timestampMillis: now + 600000, childProfileId: "guest-child", taskId: "7", taskTitle: "Read", completed: false };
  return { store, run, session, task, now, raw: () => JSON.parse(storage.getItem(GUEST_DATA_KEY)), fail: value => { fail = value; } };
}

test("focus logs retain start date over midnight and distinguish task, routine and today-only activity", async () => {
  const { focusLog } = await import("../app/src/focus-result.mjs");
  const { run, now } = await fixture();
  const stopped = focusLog(run, false, now + 600000);
  assert.equal(stopped.date, "2026-10-23"); assert.equal(stopped.start_minute, 1435); assert.equal(stopped.end_minute, 5);
  assert.equal(stopped.source, "TIMER"); assert.equal(stopped.task_id, 7); assert.equal(stopped.category, "STUDY");
  assert.equal(focusLog({ ...run, task: { ...run.task, activityKind: "routines" } }, true, now + 600000).category, "ROUTINE");
  const free = focusLog({ ...run, task: { ...run.task, isFree: true, name: "Draw today", taskType: "CUSTOM" } }, true, now + 600000);
  assert.equal(free.task_id, null); assert.equal(free.name, "Draw today"); assert.equal(free.source, "TIMER_DONE");
});

test("session and actual finish atomically, retries keep one result, failed save changes neither", async () => {
  const { focusLog } = await import("../app/src/focus-result.mjs");
  const { store, run, session, now, raw, fail } = await fixture();
  await store.writeExtra("dayLogs", focusLog(run, false));
  const before = raw(); fail(true);
  await assert.rejects(store.finishFocusResult(session, focusLog(run, false, now + 600000)));
  assert.deepEqual(raw(), before); assert.equal(store.state().sessions.length, 0);
  fail(false);
  await store.finishFocusResult(session, focusLog(run, false, now + 600000));
  await store.finishFocusResult(session, focusLog(run, false, now + 600000));
  assert.equal(store.state().sessions.length, 1); assert.equal(store.state().dayLogs.length, 1);
  assert.equal(store.state().dayLogs[0].entity.end_minute, 5);
  assert.equal(store.state().sessions[0].entity.durationSeconds, 180, "focus time excludes pauses while timeline shows wall times");
});

test("manual edits and tombstones remain authoritative when finishing focus", async () => {
  const { focusLog } = await import("../app/src/focus-result.mjs");
  for (const deleted of [false, true]) {
    const { store, run, session, now } = await fixture();
    await store.writeExtra("dayLogs", { ...focusLog(run, false), source: "MANUAL", end_minute: 1200 }, deleted);
    await store.finishFocusResult(session, focusLog(run, false, now + 600000));
    assert.equal(store.state().sessions.length, 1);
    if (deleted) assert.equal(store.state().dayLogs.length, 0);
    else assert.equal(store.state().dayLogs[0].entity.end_minute, 1200);
  }
});

test("routine session, completion and actual are one atomic result and reject malformed profiles", async () => {
  const { focusLog } = await import("../app/src/focus-result.mjs");
  const { store, run, session, now } = await fixture();
  const routine = { id: 7, title: "Read", deadlineMinutes: 960, repeatDaysMask: 127, enabled: true, childProfileId: "guest-child", linkedTimerMinutes: 25, createdAtMillis: 1 };
  await store.write("routines", routine);
  const completion = { routineId: 7, occurrenceDate: "2026-10-23", scheduledDeadlineMillis: now, completedAtMillis: now + 600000, status: "LATE" };
  const log = focusLog({ ...run, task: { ...run.task, activityKind: "routines" } }, true, now + 600000);
  const savedSession = { ...session, taskId: "routine:7", completed: true };
  await assert.rejects(store.finishFocusResult({ ...savedSession, childProfileId: "other" }, log, completion));
  assert.equal(store.state().sessions.length, 0);
  await store.finishFocusResult(savedSession, log, completion);
  assert.equal(store.state().sessions[0].entity.taskId, "routine:7");
  assert.equal(store.state().completions.length, 1); assert.equal(store.state().dayLogs[0].entity.task_id, 7);
});

test("delete/undo preserves disabled task identity and handles same-clock versions", async () => {
  const { store, task, raw } = await fixture();
  await store.write("tasks", task);
  await store.changeActivity("tasks", task, true);
  const deletedVersion = raw().docs.tasks[7].updatedAtMillis;
  assert.equal(store.state().tasks.length, 0);
  await store.changeActivity("tasks", task, false);
  assert.deepEqual(store.state().tasks[0].entity, task);
  assert(raw().docs.tasks[7].updatedAtMillis > deletedVersion);
  await assert.rejects(store.changeActivity("tasks", task, false), /vừa thay đổi/);
});

test("routine delete and undo atomically retain completion IDs; write failure keeps both", async () => {
  const { store, raw, fail, now } = await fixture();
  const routine = { id: 7, title: "Read", deadlineMinutes: 960, repeatDaysMask: 127, enabled: true, childProfileId: "guest-child", linkedTimerMinutes: null, createdAtMillis: 1 };
  const completion = { routineId: 7, occurrenceDate: "2026-10-23", scheduledDeadlineMillis: now, completedAtMillis: now, status: "ON_TIME" };
  await store.write("routines", routine); await store.write("completions", completion);
  const before = raw(); fail(true);
  await assert.rejects(store.changeActivity("routines", routine, true, [completion]));
  assert.deepEqual(raw(), before);
  fail(false); await store.changeActivity("routines", routine, true, [completion]);
  assert.equal(store.state().routines.length, 0); assert.equal(store.state().completions.length, 0);
  await store.changeActivity("routines", routine, false, [completion]);
  assert.equal(store.state().routines[0].entity.id, 7); assert.equal(store.state().completions[0].id, "7_2026-10-23");
});

test("daily status is shared: paused/running redo, done, skip/undo and distinct namespaces", async () => {
  const { activity, occurrenceStatus } = await import("../app/src/activities.mjs");
  const { task, run } = await fixture();
  const item = activity("tasks", task), date = "2026-10-23";
  const log = { deleted: false, entity: { profile_id: "guest-child", task_id: 7, category: "STUDY", date, source: "SKIP" } };
  const data = { dayLogs: [log], sessions: [], completions: [] };
  assert.equal(occurrenceStatus(item, date, data), "Bỏ qua hôm nay");
  assert.equal(occurrenceStatus(item, "2026-10-30", data), "Chưa làm");
  assert.equal(occurrenceStatus(item, date, data, { ...run, paused: false }), "Đang làm");
  assert.equal(occurrenceStatus(item, date, data, { ...run, paused: true }), "Tạm dừng");
  log.entity.source = "TIMER_DONE"; assert.equal(occurrenceStatus(item, date, data), "✓ Đã hoàn thành");
  log.deleted = true; assert.equal(occurrenceStatus(item, date, data), "Chưa làm");
});
