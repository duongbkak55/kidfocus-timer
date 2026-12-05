/*
 * KidFocus domain core — canonical contract rules (R2).
 * Pure JS, no DOM/Firebase. The web app delegates to this file (web/app/src/model.ts,
 * main.tsx); Android ports the same rules to Kotlin and both sides must pass the same
 * fixtures in shared/contract/fixtures/*.json.
 *
 * Web golden test:  shared/contract/test/contract-golden.test.js
 * Android golden:   app/src/test/java/com/kidfocus/timer/domain/contract/ContractGoldenTest.kt
 */
(function (root) {
  'use strict';

  const GOAL_DEFAULT = 60, GOAL_MIN = 30, GOAL_MAX = 240;
  const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
  const int = (v, fb) => (typeof v === 'number' && Number.isFinite(v) ? Math.trunc(v) : fb);

  // Local calendar day from a "yyyy-mm-dd" string (same semantics as Kotlin LocalDate / web local Date).
  function localDate(dateISO) {
    const [y, m, d] = String(dateISO).split('-').map(Number);
    return new Date(y, m - 1, d);
  }
  function toISO(date) {
    return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
  }
  function prevDay(dateISO) {
    const d = localDate(dateISO);
    d.setDate(d.getDate() - 1);
    return toISO(d);
  }

  /** Daily goal in minutes: one source of truth = settings, default 60, clamped 30..240 (R1/N3). */
  function dailyGoalMinutes(settings) {
    return clamp(int(settings && settings.dailyGoalMinutes, GOAL_DEFAULT), GOAL_MIN, GOAL_MAX);
  }

  /** Daily goal progress as a fraction 0..1 (Home screen bar). */
  function goalProgress(minutes, goal) {
    const g = int(goal, GOAL_DEFAULT);
    if (g <= 0) return 0;
    return clamp(int(minutes, 0) / g, 0, 1);
  }

  /** Today's focus minutes = floor(sum of FOCUS session seconds / 60); breaks excluded. */
  function focusMinutes(sessions) {
    const total = (sessions || [])
      .filter((s) => s && s.isFocus)
      .reduce((acc, s) => acc + Math.max(0, int(s.durationSeconds, 0)), 0);
    return Math.floor(total / 60);
  }

  /**
   * Current streak in days: start at today if completed, else yesterday;
   * count consecutive completed days backwards. Mirrors RoutineInsights.weeklySummary.
   */
  function streakDays(completedISO, todayISO) {
    const done = new Set(completedISO || []);
    let cursor = done.has(todayISO) ? todayISO : prevDay(todayISO);
    let streak = 0;
    while (done.has(cursor)) {
      streak += 1;
      cursor = prevDay(cursor);
    }
    return streak;
  }

  /**
   * Streak from completion docs (web/cloud shape): rows like { deleted, entity: { occurrenceDate } }.
   * Distinct completed dates feed streakDays — same derivation as Android RoutineInsights.
   */
  function streakFromCompletions(completions, todayISO) {
    const dates = new Set();
    for (const row of completions || []) {
      if (row && !row.deleted && row.entity && row.entity.occurrenceDate)
        dates.add(String(row.entity.occurrenceDate));
    }
    return streakDays([...dates], todayISO);
  }

  /* ---------- learning difficulty (R3): 3 levels Dễ/Vừa/Khó per game ---------- */
  const DIFFICULTY_NAMES = { 1: 'Dễ', 2: 'Vừa', 3: 'Khó' };
  /** Display name for a difficulty level 1..3 (Dễ/Vừa/Khó). */
  function difficultyName(diff) {
    return DIFFICULTY_NAMES[int(diff, 2)] || DIFFICULTY_NAMES[2];
  }
  /** Cycle Dễ(1) -> Vừa(2) -> Khó(3) -> Dễ(1). */
  function nextDifficulty(diff) {
    return (int(diff, 2) % 3) + 1;
  }
  /**
   * Engine level for a chosen difficulty: Khó -> 3, otherwise 2.
   * Level 1 is reserved for the 4-5 "Làm quen" band and must be forced by the caller.
   */
  function engineLevel(diff) {
    return int(diff, 2) === 3 ? 3 : 2;
  }

  /** Task on date: daysOfWeek keeps java.util.Calendar encoding "1=Sunday..7=Saturday". */
  function taskOnDate(daysOfWeek, dateISO) {
    const calDay = localDate(dateISO).getDay() + 1; // 1=Sunday..7=Saturday
    return String(daysOfWeek ?? '')
      .split(',')
      .map((x) => parseInt(x.trim(), 10))
      .includes(calDay);
  }

  /** Routine on date: repeatDaysMask bit (ISO day - 1), Monday = bit 0, Sunday = bit 6. */
  function routineOnDate(repeatDaysMask, dateISO) {
    const jsDay = localDate(dateISO).getDay(); // 0=Sunday..6=Saturday
    const iso = jsDay === 0 ? 7 : jsDay; // 1=Monday..7=Sunday
    return (int(repeatDaysMask, 0) & (1 << (iso - 1))) !== 0;
  }

  const api = {
    GOAL_DEFAULT, GOAL_MIN, GOAL_MAX,
    dailyGoalMinutes, goalProgress, focusMinutes, streakDays, streakFromCompletions,
    difficultyName, nextDifficulty, engineLevel, DIFFICULTY_NAMES,
    taskOnDate, routineOnDate,
  };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.KidFocusRules = api;
})(typeof self !== 'undefined' ? self : this);
