// UI adapter only. Original IDs, collections and all history remain unchanged.
export function activity(kind, entity) {
  const task = kind === "tasks";
  return { kind, entity, key: `${kind}:${entity.id}`, name: String(task ? entity.name : entity.title),
    minute: task ? Number(entity.hour) * 60 + Number(entity.minute) : Number(entity.deadlineMinutes),
    timer: task ? Number(entity.focusDurationMinutes) : entity.linkedTimerMinutes == null ? null : Number(entity.linkedTimerMinutes),
    days: task ? String(entity.daysOfWeek).split(",").map(Number).sort() : Array.from({ length: 7 }, (_, i) => i + 1)
      .filter(day => (Number(entity.repeatDaysMask) & (1 << ((day === 1 ? 7 : day - 1) - 1))) !== 0),
  };
}
export function activities(data, profileId) {
  return ["tasks", "routines"].flatMap(kind => data[kind]
    .filter(row => !row.deleted && row.entity.childProfileId === profileId)
    .map(row => activity(kind, row.entity))).sort((a, b) => a.minute - b.minute || a.key.localeCompare(b.key));
}
export function onDate(item, date) { return Boolean(item.entity.enabled) && item.days.includes(date.getDay() + 1); }
export function duplicatePairs(items) {
  const normalized = text => text.trim().replace(/\s+/g, " ").toLocaleLowerCase("vi-VN");
  return items.filter(a => a.kind === "tasks" && a.entity.enabled).flatMap(a => items
    .filter(b => b.kind === "routines" && b.entity.enabled && a.entity.childProfileId === b.entity.childProfileId &&
      normalized(a.name) === normalized(b.name) && a.minute === b.minute && String(a.days) === String(b.days) &&
      (b.timer == null || a.timer === b.timer)).map(b => ({ keep: a, redundant: b })));
}
export function focusEntity(item) {
  return { ...item.entity, id: item.kind === "tasks" ? item.entity.id : item.key, activityId: item.entity.id, activityKind: item.kind,
    name: item.name, focusDurationMinutes: item.timer ?? 25 };
}
// ROUTINE is the existing category namespace for routine IDs. A legacy task and routine may share an ID.
export function matchesOccurrence(item, entry, date) {
  return !entry.deleted && entry.profile_id === item.entity.childProfileId && entry.date === date &&
    Number(entry.task_id) === Number(item.entity.id) && (entry.category === "ROUTINE") === (item.kind === "routines");
}

export function isFinishedEntry(entry) {
  return !entry.deleted && (entry.source === "TIMER_DONE" || entry.source === "MANUAL" && entry.end_minute != null);
}
