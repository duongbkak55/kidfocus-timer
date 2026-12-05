// R4 step 2: unit tests for the pure push-reminder rules (no deploy, no network).
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { inQuietHours, isReminderWindow, subscriptionId, occurrenceKey, isoDayBit, dateISOInZone, minuteOfDayInZone } = require('../push.js')._test;

test('inQuietHours: overnight window 20:00-07:00', () => {
  assert.equal(inQuietHours(1200, 1200, 420), true);  // 20:00
  assert.equal(inQuietHours(0, 1200, 420), true);     // 00:00
  assert.equal(inQuietHours(419, 1200, 420), true);   // 06:59
  assert.equal(inQuietHours(420, 1200, 420), false);  // 07:00
  assert.equal(inQuietHours(720, 1200, 420), false);  // 12:00
  assert.equal(inQuietHours(1199, 1200, 420), false); // 19:59
});

test('inQuietHours: same-day window 12:00-13:00 and disabled when start==end', () => {
  assert.equal(inQuietHours(730, 720, 780), true);
  assert.equal(inQuietHours(719, 720, 780), false);
  assert.equal(inQuietHours(900, 720, 720), false);
});

test('isReminderWindow: remindBefore back from deadline, plus grace', () => {
  // deadline 19:00 (1140), remind 15 -> window 1125..1170
  assert.equal(isReminderWindow(1124, 1140, 15), false);
  assert.equal(isReminderWindow(1125, 1140, 15), true);
  assert.equal(isReminderWindow(1140, 1140, 15), true);
  assert.equal(isReminderWindow(1170, 1140, 15), true); // grace 30
  assert.equal(isReminderWindow(1171, 1140, 15), false);
});

test('subscriptionId is stable and endpoint-scoped', () => {
  const a = subscriptionId('https://push.example.com/abc');
  assert.equal(a, subscriptionId('https://push.example.com/abc'));
  assert.notEqual(a, subscriptionId('https://push.example.com/abd'));
  assert.equal(a.length, 32);
});

test('occurrenceKey matches the completions natural key format', () => {
  assert.equal(occurrenceKey(7, '2026-12-05'), '7_2026-12-05');
});

test('isoDayBit: Monday=bit0 ... Sunday=bit6 (repeatDaysMask contract)', () => {
  assert.equal(isoDayBit('2026-12-07'), 1);  // Monday
  assert.equal(isoDayBit('2026-12-09'), 4);  // Wednesday
  assert.equal(isoDayBit('2026-12-06'), 64); // Sunday
});

test('zone helpers use Asia/Ho_Chi_Minh, not server local time', () => {
  // 2026-12-05T18:30:00Z = 2026-12-06 01:30 in Ho_Chi_Minh
  const now = new Date('2026-12-05T18:30:00Z');
  assert.equal(dateISOInZone(now, 'Asia/Ho_Chi_Minh'), '2026-12-06');
  assert.equal(minuteOfDayInZone(now, 'Asia/Ho_Chi_Minh'), 90); // 01:30
});
