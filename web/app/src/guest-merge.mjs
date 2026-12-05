// R1/N4: merge browser guest data into a freshly signed-in account.
// Pure planning + winner logic lives here so node --test can cover it without Firestore;
// cloud.ts executes the plan inside pickWinner transactions.
import reference from "../../../shared/sync/sync-v2.js";
import * as extraSync from "./extra-sync.mjs";

export const GUEST_MERGE_DONE_KEY = "kidfocus-web-guest-merge-done";

export const CORE_COLLECTIONS = ["profiles", "tasks", "routines", "completions", "sessions"];
export const EXTRA_COLLECTIONS = ["dayLogs", "learning"];
export const ALL_COLLECTIONS = [...CORE_COLLECTIONS, ...EXTRA_COLLECTIONS];

const parseDoc = (collection, id, data) =>
  CORE_COLLECTIONS.includes(collection)
    ? reference.fromDoc(collection, id, data)
    : extraSync.fromDoc(collection, id, data);

const pickWinner = (collection, local, remote) =>
  CORE_COLLECTIONS.includes(collection)
    ? reference.pickWinner(collection, local, remote)
    : extraSync.pickWinner(collection, local, remote);

/**
 * Flatten validated guest records into mergeable docs.
 * Invalid rows are skipped (same tolerance as GuestStore reads).
 * Returns { docs: [{ collection, id, data }], settings: data | null }.
 */
export function planGuestMerge(records) {
  if (!records || typeof records !== "object") return { docs: [], settings: null };
  const docs = [];
  for (const name of ALL_COLLECTIONS) {
    const bucket = records.docs?.[name];
    if (!bucket || typeof bucket !== "object") continue;
    for (const [id, data] of Object.entries(bucket)) {
      if (parseDoc(name, id, data)) docs.push({ collection: name, id, data });
    }
  }
  const settings =
    records.settings && extraSync.fromDoc("settings", "settings", records.settings)
      ? records.settings
      : null;
  return { docs, settings };
}

/**
 * Decide whether a guest doc should be written over the current remote doc.
 * Returns the guest data to write, or null to keep the remote doc.
 * LWW via the shared pickWinner policy: a newer account doc always wins, so the
 * merge never overwrites newer account data and re-running is a no-op.
 */
export function mergeDecision(collection, id, guestData, remoteData) {
  const local = parseDoc(collection, id, guestData);
  if (!local) return null;
  const remote = remoteData ? parseDoc(collection, id, remoteData) : null;
  return pickWinner(collection, local, remote) === "local" ? guestData : null;
}
