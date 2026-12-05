// R2 golden tests (web side): run shared/contract/fixtures against the same JS modules
// the web app uses. Android runs the same fixtures in ContractGoldenTest.kt.
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const rules = require('../rules.js');
const sync = require('../../sync/sync-v2.js');
const extraSync = require('../../../web/app/src/extra-sync.mjs');
const { mergeDecision } = require('../../../web/app/src/guest-merge.mjs');

const fx = (n) => require(path.join(__dirname, '..', 'fixtures', n));
const cases = fx('core-rules.json').cases;
const byId = Object.fromEntries(cases.map((c) => [c.id, c]));

test('contract fixture is well-formed', () => {
  assert.equal(fx('core-rules.json').schemaVersion, 1);
  assert.ok(cases.length >= 20);
  for (const c of cases) assert.ok(c.id && c.rule && 'expected' in c, c.id);
});

test('dailyGoal: single default 60, clamp 30..240 (R1/N3)', () => {
  for (const c of cases.filter((c) => c.rule === 'dailyGoal')) {
    assert.equal(rules.dailyGoalMinutes(c.input), c.expected, c.id);
    // The synced settings parser must agree — this is what the Settings screen reads.
    assert.equal(sync.parseSettings(c.input).dailyGoalMinutes, c.expected, c.id + ' (parseSettings)');
  }
});

test('goalProgress: fraction clamped to 0..1', () => {
  for (const c of cases.filter((c) => c.rule === 'goalProgress')) {
    assert.equal(rules.goalProgress(c.input.minutes, c.input.goal), c.expected, c.id);
  }
});

test('focusMinutes: floor of the SUM of focus seconds / 60, breaks excluded', () => {
  for (const c of cases.filter((c) => c.rule === 'focusMinutes')) {
    assert.equal(rules.focusMinutes(c.input.sessions), c.expected, c.id);
  }
});

test('streak: consecutive completed days ending today or yesterday', () => {
  for (const c of cases.filter((c) => c.rule === 'streak')) {
    assert.equal(rules.streakDays(c.input.completed, c.input.today), c.expected, c.id);
  }
});

test('R3: web derives the same streak as Android from completion docs on the same fixture', () => {
  // Same derivation the Today screen uses (streakFromCompletions over data.completions).
  for (const c of cases.filter((c) => c.rule === 'streak')) {
    const completionRows = c.input.completed.map((date) => ({
      deleted: false,
      entity: { routineId: 1, occurrenceDate: date, status: 'ON_TIME' },
    }));
    // A deleted tombstone and a duplicate routine must not change the streak.
    completionRows.push({ deleted: true, entity: { routineId: 2, occurrenceDate: c.input.today, status: 'ON_TIME' } });
    completionRows.push({ deleted: false, entity: { routineId: 2, occurrenceDate: c.input.completed[0], status: 'LATE' } });
    assert.equal(rules.streakFromCompletions(completionRows, c.input.today), c.expected, c.id);
  }
});

test('R3 difficulty: 3 levels Dễ/Vừa/Khó with cycling and engine mapping', () => {
  for (const c of cases.filter((c) => c.rule === 'difficultyName')) {
    assert.equal(rules.difficultyName(c.input.diff), c.expected, c.id);
  }
  for (const c of cases.filter((c) => c.rule === 'nextDifficulty')) {
    assert.equal(rules.nextDifficulty(c.input.diff), c.expected, c.id);
  }
  for (const c of cases.filter((c) => c.rule === 'engineLevel')) {
    assert.equal(rules.engineLevel(c.input.diff), c.expected, c.id);
  }
});

test('taskOnDate: Calendar day encoding (1=Sunday..7=Saturday)', () => {
  for (const c of cases.filter((c) => c.rule === 'taskOnDate')) {
    assert.equal(rules.taskOnDate(c.input.daysOfWeek, c.input.date), c.expected, c.id);
  }
});

test('routineOnDate: ISO repeatDaysMask, Monday = bit 0', () => {
  for (const c of cases.filter((c) => c.rule === 'routineOnDate')) {
    assert.equal(rules.routineOnDate(c.input.repeatDaysMask, c.input.date), c.expected, c.id);
  }
});

test('guestMerge: LWW winner per doc (R1/N4)', () => {
  const base = sync.toDoc('tasks', {
    id: 42, taskType: 'READING', name: 'Đọc sách', emoji: '📚', hour: 16, minute: 0,
    daysOfWeek: '2', focusDurationMinutes: 25, breakDurationMinutes: 5,
    enabled: true, isCustom: true, childProfileId: 'be-na',
  }, { nowMillis: 1, deviceId: 'x' }).data;
  for (const c of cases.filter((c) => c.rule === 'guestMerge')) {
    const guestDoc = { ...base, updatedAtMillis: c.input.guest.updatedAtMillis, deviceId: c.input.guest.deviceId };
    const remoteDoc = c.input.remote
      ? { ...base, updatedAtMillis: c.input.remote.updatedAtMillis, deviceId: c.input.remote.deviceId }
      : null;
    const winner = mergeDecision('tasks', '42', guestDoc, remoteDoc);
    const expected = c.expected === 'local' ? guestDoc : null;
    assert.deepEqual(winner, expected, c.id);
  }
});

test('sample-data: every entity round-trips with schemaVersion 2', () => {
  const sample = fx('sample-data.json');
  assert.equal(sample.schemaVersion, 2);
  const ctx = { nowMillis: 2000, deviceId: 'golden' };
  for (const doc of sample.docs.profiles) {
    const d = sync.toDoc('profiles', doc, ctx);
    assert.equal(d.data.schemaVersion, 2);
    assert.deepEqual(sync.fromDoc('profiles', d.id, d.data).entity, doc);
  }
  for (const doc of sample.docs.tasks) {
    const d = sync.toDoc('tasks', doc, ctx);
    assert.equal(d.data.schemaVersion, 2);
    assert.deepEqual(sync.fromDoc('tasks', d.id, d.data).entity, doc);
  }
  for (const doc of sample.docs.routines) {
    const d = sync.toDoc('routines', doc, ctx);
    assert.equal(d.data.schemaVersion, 2);
    assert.deepEqual(sync.fromDoc('routines', d.id, d.data).entity, doc);
  }
  for (const doc of sample.docs.completions) {
    const d = sync.toDoc('completions', doc, ctx);
    assert.equal(d.id, `${doc.routineId}_${doc.occurrenceDate}`);
    assert.deepEqual(sync.fromDoc('completions', d.id, d.data).entity, doc);
  }
  for (const doc of sample.docs.sessions) {
    const d = sync.toDoc('sessions', doc, ctx);
    assert.equal(d.data.schemaVersion, 2);
    assert.deepEqual(sync.fromDoc('sessions', d.id, d.data).entity, doc);
  }
  for (const doc of sample.docs.dayLogs) {
    const { schemaVersion, id, updated_at, ...entity } = doc;
    const d = extraSync.toDoc('dayLogs', { ...entity, id: doc.id }, ctx);
    assert.equal(d.data.schemaVersion, 2);
    const parsed = extraSync.fromDoc('dayLogs', d.id, d.data);
    const { updated_at: parsedUpdated, ...parsedEntity } = parsed.entity;
    assert.deepEqual(parsedEntity, entity);
    assert.ok(parsedUpdated >= doc.created_at);
  }
  const settings = extraSync.toDoc('settings', sample.docs.settings, ctx);
  assert.equal(settings.data.schemaVersion, 2);
  assert.equal(settings.data.dailyGoalMinutes, 60);
});
