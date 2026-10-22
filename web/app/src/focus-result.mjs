import sync from "../../../shared/sync/sync-v2.js";
import * as extra from "./extra-sync.mjs";

/** @param {any} run @param {boolean} completed @param {number|null} endedAt */
export function focusLog(run, completed, endedAt = null) {
  const start = new Date(run.createdAt), end = endedAt == null ? null : new Date(endedAt);
  const routine = run.task.activityKind === "routines";
  const taskId = run.task.isFree ? null : Number(run.task.activityId ?? run.task.id);
  const type = String(run.task.taskType ?? "CUSTOM");
  const category = routine ? "ROUTINE" : run.task.isFree ? "OTHER" :
    ["MORNING_STUDY", "AFTERNOON_STUDY", "WEEKEND_STUDY", "MUSIC_PRACTICE", "HOMEWORK", "READING", "TEST_PRACTICE", "LEARNING_GAMES", "CUSTOM"].includes(type) ? "STUDY" :
    ["BRUSH_TEETH", "BATH", "EXERCISE", "SLEEP"].includes(type) ? "HYGIENE" :
    ["MAKE_BED", "CLEAN_ROOM", "WASH_DISHES", "BREAKFAST", "LUNCH", "DINNER"].includes(type) ? "CHORES" :
    ["GAME_TIME", "TV_TIME", "OUTDOOR_PLAY", "ART"].includes(type) ? "ENTERTAINMENT" : "OTHER";
  return { id: run.logId, profile_id: run.task.childProfileId,
    date: `${start.getFullYear()}-${String(start.getMonth()+1).padStart(2,"0")}-${String(start.getDate()).padStart(2,"0")}`,
    task_id: Number.isSafeInteger(taskId) && taskId > 0 ? taskId : null, name: run.task.name, category,
    start_minute: start.getHours()*60 + start.getMinutes(), end_minute: end == null ? null : end.getHours()*60+end.getMinutes(),
    source: completed ? "TIMER_DONE" : "TIMER", created_at: run.createdAt };
}
export function focusResultDocs(session, log, completion, options) {
  if (session.childProfileId !== log.profile_id || !["TIMER", "TIMER_DONE"].includes(log.source) || log.end_minute == null ||
      (session.completed ? "TIMER_DONE" : "TIMER") !== log.source) throw Error("Kết quả phiên không hợp lệ.");
  const result = [ { kind: "sessions", doc: sync.toDoc("sessions", session, options) },
    { kind: "dayLogs", doc: extra.toDoc("dayLogs", log, options) } ];
  if (completion) result.push({ kind: "completions", doc: sync.toDoc("completions", completion, options) });
  if (result.some(row => !row.doc)) throw Error("Kết quả phiên không hợp lệ.");
  return result;
}
export function canFinishLog(parsed) { return !parsed || !parsed.deleted && parsed.entity.source === "TIMER" && parsed.entity.end_minute == null; }
