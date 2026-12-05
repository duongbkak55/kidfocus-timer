const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const sync = require("../../shared/sync/sync-v2.js");

const REPO_ROOT = path.resolve(__dirname, "..", "..");

test("R1/N3: dailyGoalMinutes has one default (60) shared by web and Android", () => {
  // Web + cloud canonical default, used by the Settings screen when no settings doc exists.
  assert.equal(sync.parseSettings({}).dailyGoalMinutes, 60);
  assert.equal(sync.parseSettings({ dailyGoalMinutes: 500 }).dailyGoalMinutes, 240);
  assert.equal(sync.parseSettings({ dailyGoalMinutes: 5 }).dailyGoalMinutes, 30);

  // Android local default must match the synced default so the Hôm nay goal
  // and the Cài đặt value never diverge for the same field.
  const timerSettings = fs.readFileSync(
    path.join(REPO_ROOT, "app/src/main/java/com/kidfocus/timer/domain/model/TimerSettings.kt"),
    "utf8",
  );
  const androidDefault = /DEFAULT_DAILY_GOAL_MINUTES\s*=\s*(\d+)/.exec(timerSettings);
  assert.ok(androidDefault, "Android DEFAULT_DAILY_GOAL_MINUTES constant not found");
  assert.equal(Number(androidDefault[1]), sync.parseSettings({}).dailyGoalMinutes);

  // Android cloud parser must agree too.
  const syncV2Model = fs.readFileSync(
    path.join(REPO_ROOT, "app/src/main/java/com/kidfocus/timer/data/cloud/SyncV2Model.kt"),
    "utf8",
  );
  const cloudDefault = /dailyGoalMinutes["']?\]?,\s*(\d+),\s*30,\s*240/.exec(syncV2Model);
  assert.ok(cloudDefault, "Android SyncV2Model dailyGoalMinutes default not found");
  assert.equal(Number(cloudDefault[1]), 60);
});

test("R1/N3: Settings screen reads the goal from the settings entity, no local constant", () => {
  const w2 = fs.readFileSync(path.join(REPO_ROOT, "web/app/src/w2.tsx"), "utf8");
  const settingsFn = w2.slice(w2.indexOf("export function Settings"));
  assert.match(settingsFn, /parseSettings\(data\.settings \?\? \{\}\)/);
  assert.match(settingsFn, /num\(draft\.dailyGoalMinutes\)/);
  assert.doesNotMatch(settingsFn, /dailyGoalMinutes\s*\?\?\s*\d+/);
});
