import reference from "../../../shared/sync/sync-v2.js";
/** @param {'tasks'|'routines'} kind @param {any} entity @param {boolean} deleted @param {any[]} completions @param {any} options */
export function activityChangeDocs(kind, entity, deleted, completions, options) {
  if (!["tasks", "routines"].includes(kind) || completions.some(row => kind !== "routines" || row.routineId !== entity.id)) throw Error("Hoạt động không hợp lệ.");
  const rows = [{ kind, doc: reference.toDoc(kind, entity, { ...options, deleted }) },
    ...completions.map(row => ({ kind: "completions", doc: reference.toDoc("completions", row, { ...options, deleted }) }))];
  if (rows.some(row => !row.doc)) throw Error("Hoạt động không hợp lệ.");
  return rows;
}
