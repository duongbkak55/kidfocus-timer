import { Fragment, render } from "preact";
import { useEffect, useLayoutEffect, useMemo, useRef, useState } from "preact/hooks";
import type { Auth, User } from "firebase/auth";
import type { Firestore } from "firebase/firestore";
import {
  CloudStore,
  checkRedirect,
  clearPrivateCache,
  emptyData,
  loadFirebase,
  loginEmail,
  loginGoogle,
  logout,
  resetPassword,
  watchAuth,
  type AppStore,
  type DataState,
} from "./cloud";
import { GuestStore, GUEST_DATA_KEY, GUEST_MODE_KEY, readGuestRecords } from "./guest-store.mjs";
import { GUEST_MERGE_DONE_KEY } from "./guest-merge.mjs";
import { subscribePush } from "./push";
import {
  atMinutes,
  dateKey,
  DAY_LABELS,
  durationLabel,
  monday,
  reference,
  routineOnDate,
  TASK_TYPES,
  taskOnDate,
  timeLabel,
  type Entity,
  type Parsed,
} from "./model";
import "./style.css";
import coreRules from "../../../shared/contract/rules.js";
import { focusLog } from "./focus-result.mjs";
import { activities, activity, onDate, duplicatePairs, focusEntity, matchesOccurrence, isFinishedEntry, occurrenceStatus } from "./activities.mjs";
import { DayLogs, LearningLink, Profiles, Settings } from "./w2";

declare global {
  interface Window { kidfocusTrack?: (name: string) => void; }
}

interface BeforeInstallPromptEvent extends Event {
  prompt(): Promise<void>;
  userChoice: Promise<{ outcome: "accepted" | "dismissed" }>;
}

type Tab =
  | "today"
  | "week"
  | "focus"
  | "history"
  | "daylog"
  | "profiles"
  | "settings"
  | "learning";
type FocusRun = {
  task: Entity;
  startedAt: number;
  elapsedBefore: number;
  totalSeconds: number;
  paused: boolean;
  createdAt: number;
  logId: string;
  endedAt?: number;
};
const blankTask = (profileId: string): Entity => ({
  id: reference.newId(),
  taskType: "CUSTOM",
  name: "",
  emoji: "⭐",
  hour: 16,
  minute: 0,
  daysOfWeek: "2,3,4,5,6",
  focusDurationMinutes: 25,
  breakDurationMinutes: 5,
  enabled: true,
  isCustom: true,
  childProfileId: profileId,
});
const blankRoutine = (profileId: string): Entity => ({
  id: reference.newId(),
  title: "",
  emoji: "⭐",
  deadlineMinutes: 21 * 60,
  repeatDaysMask: 127,
  reminderMinutesBefore: 15,
  enabled: true,
  linkedTimerMinutes: null,
  createdAtMillis: Date.now(),
  childProfileId: profileId,
});
const stringValue = (value: unknown) =>
  typeof value === "string" ? value : String(value ?? "");
const numberValue = (value: unknown) => Number(value ?? 0);
const labelDate = (date: Date) =>
  date.toLocaleDateString("vi-VN", {
    weekday: "long",
    day: "numeric",
    month: "numeric",
  });
const alive = (rows: Parsed[], profileId: string) =>
  rows.filter((row) => row.entity.childProfileId === profileId);

function App() {
  const [guestMode, setGuestMode] = useState(() => {
    try { return localStorage.getItem(GUEST_MODE_KEY) === "yes"; }
    catch { return false; }
  });
  const [auth, setAuth] = useState<Auth | null>(null);
  const [db, setDb] = useState<Firestore | null>(null);
  const [user, setUser] = useState<User | null>(null);
  const [startupError, setStartupError] = useState("");
  const [data, setData] = useState<DataState>(emptyData());
  const [store, setStore] = useState<AppStore | null>(null);
  const [profileId, setProfileId] = useState("default");
  const [tab, setTab] = useState<Tab>("today");
  const [menuOpen, setMenuOpen] = useState(false);
  const [notice, setNotice] = useState("");
  const [guestMergePrompt, setGuestMergePrompt] = useState(false);
  const [guestMerging, setGuestMerging] = useState(false);
  const [installPrompt, setInstallPrompt] = useState<BeforeInstallPromptEvent | null>(null);
  const [guestBannerDismissed, setGuestBannerDismissed] = useState(() => {
    try { return localStorage.getItem("kidfocus-guest-banner-dismissed") === "yes"; } catch { return false; }
  });
  const [selectedTask, setSelectedTask] = useState<Entity | null>(null);
  const [focusMinutes, setFocusMinutes] = useState(25);
  const [run, setRun] = useState<FocusRun | null>(null);
  const [pendingFocus, setPendingFocus] = useState<{ task: Entity; minutes: number } | "account" | "stop" | null>(null);
  const [savingFocus, setSavingFocus] = useState(false);
  const [focusSaveError, setFocusSaveError] = useState("");
  const focusDialog = useRef<HTMLDivElement>(null);
  const [tick, setTick] = useState(Date.now());
  const runRef = useRef<FocusRun | null>(null);
  const finishing = useRef(false);
  const focusSessionId = useRef<number | null>(null);
  const focusStartWrite = useRef<Promise<void> | undefined>(undefined);
  const wakeLock = useRef<WakeLockSentinel | null>(null);
  const audioRef = useRef<AudioContext | null>(null);

  // R4 PWA: register the app-shell service worker and capture the install prompt.
  useEffect(() => {
    if ("serviceWorker" in navigator) {
      navigator.serviceWorker.register("/app/sw.js").catch(() => { /* offline shell unavailable */ });
    }
    const onInstallable = (event: Event) => { event.preventDefault(); setInstallPrompt(event as BeforeInstallPromptEvent); };
    window.addEventListener("beforeinstallprompt", onInstallable);
    return () => window.removeEventListener("beforeinstallprompt", onInstallable);
  }, []);
  useEffect(() => {
    if (guestMode) return;
    let unsubscribe = () => {};
    let cancelled = false;
    loadFirebase()
      .then(({ auth: readyAuth, db: readyDb }) => {
        if (cancelled) return;
        setStartupError("");
        setAuth(readyAuth);
        setDb(readyDb);
        checkRedirect(readyAuth).catch((error) => setNotice(error.message));
        unsubscribe = watchAuth(readyAuth, setUser);
      })
      .catch((error) => { if (!cancelled) setStartupError(error.message); });
    return () => { cancelled = true; unsubscribe(); };
  }, [guestMode]);
  useEffect(() => {
    if (guestMode) {
      try {
        const next = new GuestStore(localStorage);
        setStore(next);
        next.start(setData);
        return () => next.stop();
      } catch (error) {
        report(error);
        setGuestMode(false);
        try { localStorage.removeItem(GUEST_MODE_KEY); } catch { /* Storage is unavailable. */ }
        return;
      }
    }
    if (!db || !user) {
      setStore(null);
      setData(emptyData());
      return;
    }
    const next = new CloudStore(db, user.uid);
    setStore(next);
    next.start(setData);
    return () => next.stop();
  }, [guestMode, db, user?.uid]);
  const profiles = data.profiles
    .map((row) => row.entity)
    .filter((entity) => !entity.archived);
  useEffect(() => {
    if (
      profiles.length &&
      !profiles.some((profile) => profile.id === profileId)
    )
      setProfileId(stringValue(profiles[0].id));
  }, [data.profiles, profileId]);
  useEffect(() => {
    runRef.current = run;
  }, [run]);
  useEffect(() => {
    if (!run || run.paused) {
      wakeLock.current?.release().catch(() => {});
      wakeLock.current = null;
      return;
    }
    const request = async () => {
      if ("wakeLock" in navigator && document.visibilityState === "visible") {
        try {
          wakeLock.current = await navigator.wakeLock.request("screen");
        } catch {
          /* unsupported or denied */
        }
      }
    };
    request();
    const visibility = () => {
      if (
        document.visibilityState === "visible" &&
        runRef.current &&
        !runRef.current.paused
      )
        request();
    };
    document.addEventListener("visibilitychange", visibility);
    return () => {
      document.removeEventListener("visibilitychange", visibility);
      wakeLock.current?.release().catch(() => {});
      wakeLock.current = null;
    };
  }, [run?.paused, run?.startedAt]);
  useEffect(() => {
    if (!run) return;
    const interval = window.setInterval(() => {
      const now = Date.now();
      setTick(now);
      const current = runRef.current;
      if (
        current &&
        !current.paused &&
        current.elapsedBefore + (now - current.startedAt) / 1000 >=
          current.totalSeconds &&
        !finishing.current
      )
        finishFocus(true);
    }, 250);
    return () => window.clearInterval(interval);
  }, [run?.startedAt, run?.paused]);

  function report(error: unknown) {
    setNotice(error instanceof Error ? error.message : String(error));
  }
  function onInstallClick(event: Event) {
    if (!installPrompt) return; // fall through to the /cai-app/ guide
    event.preventDefault();
    void installPrompt.prompt();
    void installPrompt.userChoice.then((choice) => { if (choice.outcome === "accepted") setInstallPrompt(null); });
  }
  // R4 step 2: after sign-in, subscribe this browser to web push reminders (permission-gated).
  useEffect(() => {
    if (guestMode || !user || !(store instanceof CloudStore)) return;
    subscribePush()
      .then((sub) => (sub ? store.savePushSubscription(sub) : null))
      .catch(() => { /* push unsupported or denied — reminders stay off for this browser */ });
  }, [guestMode, user?.uid, store]);
  // R1/N4: first login with leftover guest data on this browser -> offer to merge.
  useEffect(() => {
    if (guestMode || !user || !(store instanceof CloudStore)) return;
    let raw: string | null = null;
    try {
      raw = localStorage.getItem(GUEST_DATA_KEY);
      if (!raw || localStorage.getItem(GUEST_MERGE_DONE_KEY) === "yes") return;
    } catch { return; }
    setGuestMergePrompt(true);
  }, [guestMode, user?.uid, store]);
  async function mergeGuestIntoAccount() {
    if (!(store instanceof CloudStore)) return;
    setGuestMerging(true);
    try {
      const records = readGuestRecords(localStorage);
      const written = await store.mergeGuest(records);
      localStorage.removeItem(GUEST_DATA_KEY);
      localStorage.removeItem(GUEST_MODE_KEY);
      localStorage.setItem(GUEST_MERGE_DONE_KEY, "yes");
      setGuestMergePrompt(false);
      setNotice(written > 0
        ? `Đã gộp ${written} mục dữ liệu khách vào tài khoản.`
        : "Tài khoản đã có dữ liệu mới hơn nên không cần gộp.");
    } catch (error) {
      report(error);
    } finally {
      setGuestMerging(false);
    }
  }
  function enterGuest() {
    try {
      localStorage.setItem(GUEST_MODE_KEY, "yes");
      setStore(null);
      setData(emptyData());
      setGuestMode(true);
      window.kidfocusTrack?.("guest_start");
      setNotice("");
      setTab("today");
    } catch (error) { report(error); }
  }
  function leaveGuest() {
    try { localStorage.removeItem(GUEST_MODE_KEY); }
    catch (error) { report(error); return; }
    setRun(null);
    runRef.current = null;
    setSelectedTask(null);
    setStore(null);
    setData(emptyData());
    setGuestMode(false);
    setStartupError("");
    setNotice("");
    setTab("today");
  }
  async function write(
    name: "tasks" | "routines" | "completions" | "sessions",
    entity: Entity,
    deleted = false,
  ) {
    if (!store) return false;
    try {
      await store.write(name, entity, deleted);
      setNotice(deleted ? "Đã xoá mục." : guestMode ? "Đã lưu trên máy này." : "Đã lưu và đồng bộ.");
      return true;
    } catch (error) {
      report(error);
      return false;
    }
  }
  async function activityAction(item: ReturnType<typeof activity>, action: "done" | "skip" | "undo") {
    if (!store) return false;
    const date = dateKey(new Date());
    const existing = data.dayLogs.find(row => matchesOccurrence(item, row.entity, date) && row.entity.source === "SKIP");
    try {
      if (action === "undo") {
        for (const row of data.dayLogs.filter(row => matchesOccurrence(item, row.entity, date) && row.entity.source === "SKIP"))
          await store.writeExtra("dayLogs", { ...row.entity, id: row.id }, true);
      } else if (action === "done" && item.kind === "routines") {
        const now = Date.now(), deadline = atMinutes(new Date(), item.minute);
        await store.write("completions", { routineId: item.entity.id, occurrenceDate: date,
          scheduledDeadlineMillis: deadline, completedAtMillis: now, status: now <= deadline ? "ON_TIME" : "LATE" });
      } else {
        const now = new Date(), minute = now.getHours() * 60 + now.getMinutes();
        await store.writeExtra("dayLogs", { id: crypto.randomUUID(), profile_id: item.entity.childProfileId,
          task_id: item.entity.id, date, name: item.name, category: item.kind === "routines" ? "ROUTINE" : "OTHER",
          start_minute: minute, end_minute: action === "skip" ? null : minute,
          source: action === "skip" ? "SKIP" : "MANUAL", created_at: Date.now() });
      }
      setNotice(action === "skip" ? "Đã bỏ qua hôm nay. Lịch tuần vẫn giữ nguyên." : action === "undo" ? "Đã hoàn tác bỏ qua." : "Đã hoàn thành hoạt động.");
      return true;
    } catch (error) { report(error); return false; }
  }
  function startFocus(
    task: Entity,
    minutes = numberValue(task.focusDurationMinutes),
  ) {
    const current = runRef.current;
    if (current) {
      setTab("focus");
      if (current.task.id !== task.id || current.task.childProfileId !== task.childProfileId)
        setPendingFocus({ task, minutes });
      return;
    }
    beginFocus(task, minutes);
  }
  function beginFocus(task: Entity, minutes: number) {
    finishing.current = false;
    focusSessionId.current = reference.newId();
    setFocusSaveError("");
    try {
      audioRef.current = new AudioContext();
      audioRef.current.resume().catch(() => {});
    } catch {
      audioRef.current = null;
    }
    setSelectedTask(task);
    const now = Date.now();
    const next = { task, startedAt: now, createdAt: now, logId: crypto.randomUUID(), elapsedBefore: 0, totalSeconds: minutes * 60, paused: false };
    focusStartWrite.current = store?.writeExtra("dayLogs", focusLog(next, false)).catch(report);
    runRef.current = next;
    setTick(now);
    setRun(next);
    setTab("focus");
  }
  function pauseFocus() {
    setRun((old) =>
      old && !old.paused
        ? {
            ...old,
            elapsedBefore:
              old.elapsedBefore + (Date.now() - old.startedAt) / 1000,
            paused: true,
          }
        : old,
    );
  }
  function resumeFocus() {
    setRun((old) =>
      old && old.paused
        ? { ...old, startedAt: Date.now(), paused: false }
        : old,
    );
  }
  function playDone() {
    try {
      const audio = audioRef.current;
      if (!audio) return;
      const oscillator = audio.createOscillator();
      const gain = audio.createGain();
      oscillator.connect(gain);
      gain.connect(audio.destination);
      oscillator.frequency.value = 740;
      gain.gain.setValueAtTime(0.08, audio.currentTime);
      gain.gain.exponentialRampToValueAtTime(0.001, audio.currentTime + 0.45);
      oscillator.start();
      oscillator.stop(audio.currentTime + 0.45);
      setTimeout(() => audio.close(), 600);
      audioRef.current = null;
    } catch {
      /* sound is optional */
    }
  }
  async function finishFocus(completed: boolean, showHistory = true): Promise<boolean> {
    const current = runRef.current;
    if (!current || finishing.current) return false;
    finishing.current = true;
    setSavingFocus(true);
    setFocusSaveError("");
    const elapsed =
      current.elapsedBefore +
      (current.paused ? 0 : (Date.now() - current.startedAt) / 1000);
    const endedAt = current.endedAt ?? Date.now();
    const session: Entity = {
      id: focusSessionId.current ?? reference.newId(),
      durationSeconds: Math.min(
        current.totalSeconds,
        Math.max(0, Math.floor(elapsed)),
      ),
      isFocus: true,
      timestampMillis: endedAt,
      childProfileId: stringValue(current.task.childProfileId),
      taskId: current.task.isFree ? null : stringValue(current.task.activityKind === "routines" ? `routine:${current.task.activityId}` : current.task.activityId ?? current.task.id),
      taskTitle: stringValue(current.task.name),
      completed,
    };
    // Keep a paused, retryable session until storage accepts the result.
    const paused = { ...current, paused: true, elapsedBefore: elapsed, endedAt };
    runRef.current = paused;
    setRun(paused);
    let saved = false;
    try {
      if (!store) throw Error("Chưa có nơi lưu dữ liệu.");
      const log = focusLog(current, completed, endedAt);
      const completion = completed && current.task.activityKind === "routines" ? {
        routineId: current.task.activityId, occurrenceDate: log.date,
        scheduledDeadlineMillis: atMinutes(new Date(current.createdAt), numberValue(current.task.deadlineMinutes)),
        completedAtMillis: endedAt,
        status: endedAt <= atMinutes(new Date(current.createdAt), numberValue(current.task.deadlineMinutes)) ? "ON_TIME" : "LATE",
      } : null;
      await focusStartWrite.current;
      await store.finishFocusResult(session, log, completion);
      saved = true;
    } catch (error) { report(error); }
    setSavingFocus(false);
    finishing.current = false;
    if (!saved) {
      setFocusSaveError("Chưa lưu được phiên. Phiên đã tạm dừng; hãy thử lại.");
      return false;
    }
    setPendingFocus(null);
    setRun(null);
    runRef.current = null;
    if (completed) {
      playDone();
      if ("Notification" in window && Notification.permission === "granted") {
        try { new Notification("KidFocus", { body: `Hoàn thành ${session.taskTitle}` }); }
        catch { /* optional notification must not hide a saved session */ }
      }
    } else {
      audioRef.current?.close().catch(() => {});
      audioRef.current = null;
    }
    if (showHistory) setTab("history");
    return true;
  }
  function requestAccountExit() {
    if (runRef.current) setPendingFocus("account");
    else exitAccount();
  }
  function exitAccount() {
    if (guestMode) leaveGuest();
    else if (auth) logout(auth, db ?? undefined).then(() => location.reload()).catch(report);
  }
  async function confirmFocusExit() {
    const action = pendingFocus;
    if (!action || !await finishFocus(false, action === "stop")) return;
    setPendingFocus(null);
    if (action === "account") exitAccount();
    else if (action !== "stop") beginFocus(action.task, action.minutes);
  }
  useEffect(() => {
    if (!pendingFocus) return;
    const previous = document.activeElement as HTMLElement | null;
    focusDialog.current?.querySelector<HTMLButtonElement>("button")?.focus();
    return () => { if (previous?.isConnected) previous.focus(); };
  }, [!!pendingFocus]);
  useEffect(() => {
    if (!run) return;
    const warn = (event: BeforeUnloadEvent) => { event.preventDefault(); event.returnValue = ""; };
    window.addEventListener("beforeunload", warn);
    return () => window.removeEventListener("beforeunload", warn);
  }, [!!run]);

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      const target = event.target as HTMLElement;
      if (pendingFocus && event.key === "Tab") {
        const buttons = Array.from(focusDialog.current?.querySelectorAll<HTMLButtonElement>("button:not(:disabled)") ?? []);
        const first = buttons[0], last = buttons[buttons.length - 1];
        if (event.shiftKey && document.activeElement === first) { last?.focus(); event.preventDefault(); }
        else if (!event.shiftKey && document.activeElement === last) { first?.focus(); event.preventDefault(); }
        return;
      }
      if (event.key === "Escape") {
        const close = document.querySelector<HTMLElement>("[role='dialog'] button[data-dismiss-dialog], [role='dialog'] button[aria-label='Đóng']");
        if (close) { close.click(); event.preventDefault(); }
      }
      if (pendingFocus || savingFocus || tab !== "focus" || event.code !== "Space" || event.repeat ||
          target.closest("button, input, select, textarea, a, [role='dialog']")) return;
      event.preventDefault();
      if (run) { if (run.paused) resumeFocus(); else pauseFocus(); }
      else if (selectedTask && focusMinutes >= 1 && focusMinutes <= 120) startFocus(selectedTask, focusMinutes);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [tab, run, selectedTask, focusMinutes, pendingFocus, savingFocus]);

  if (startupError && !guestMode)
    return (
      <main class="setup">
        <div class="brand">
          <span class="mark">K</span> KidFocus
        </div>
        <h1>Chưa thể mở ứng dụng web</h1>
        <p>{startupError}</p>
        <p class="muted">
          Bản web cần cấu hình Firebase public của dự án. Ứng dụng Android vẫn
          hoạt động bình thường.
        </p>
        <button class="primary full" onClick={enterGuest}>Dùng thử không cần đăng nhập</button>
      </main>
    );
  if (!auth && !guestMode)
    return (
      <main class="setup">
        <div class="brand">
          <span class="mark">K</span> KidFocus
        </div>
        <p>Đang mở ứng dụng…</p>
      </main>
    );
  if (!user && !guestMode) return <Login auth={auth!} db={db} notice={notice} onError={report} onGuest={enterGuest} />;

  return (
    <div class="app-shell">
      <aside class="side-nav" aria-label="Điều hướng màn hình lớn">
        <div class="brand"><span class="mark">K</span><span>KidFocus</span></div>
        <div class="side-account">
          <label>Hồ sơ bé
            <select value={profileId} onChange={event => setProfileId(event.currentTarget.value)}>
              {profiles.length ? profiles.map(profile =>
                <option key={stringValue(profile.id)} value={stringValue(profile.id)}>
                  {stringValue(profile.avatarEmoji)} {stringValue(profile.name)}
                </option>) : <option value="default">Bé của tôi</option>}
            </select>
          </label>
          <button class={`sync-chip ${data.sync === "Lỗi" ? "error" : ""}`}
            onClick={() => store?.retry()} disabled={guestMode}
            title={guestMode ? "Dữ liệu chỉ lưu trên trình duyệt này" : data.error || "Đồng bộ lại"}>
            {data.sync === "Lỗi" ? "↻" : data.sync === "Đã đồng bộ" ? "✓" : "◌"} {data.sync}
          </button>
        </div>
        <nav class="side-links" aria-label="Các màn hình">
          {([
            ["today", "☀️", "Hôm nay"], ["week", "🗓️", "Lịch"],
            ["focus", "⏱️", "Tập trung"], ["history", "🏅", "Đã xong"],
            ["daylog", "📝", "Nhật ký ngày"], ["profiles", "🐣", "Hồ sơ bé"],
            ["settings", "⚙️", "Cài đặt"], ["learning", "🧠", "Luyện tư duy"],
          ] as const).map(([target, icon, label]) =>
            <button key={target} aria-current={tab === target ? "page" : undefined} onClick={() => setTab(target)}>
              <span aria-hidden="true">{icon}</span><span>{label}</span>
            </button>)}
        </nav>
      </aside>
      <header class="topbar">
        <div class="brand">
          <span class="mark">K</span>
          <span class="brand-name">KidFocus</span>
        </div>
        <div class="header-actions">
          <a class="install-pill" href="/cai-app/" onClick={onInstallClick} data-umami-event="install_click"><span aria-hidden="true">📲</span> Cài app</a>
          <button
            aria-expanded={menuOpen}
            aria-controls="more-menu"
            onClick={() => setMenuOpen((open) => !open)}
          >
            ☰ Thêm
          </button>
          <button
            class="text-button"
            onClick={requestAccountExit}
          >
            {guestMode ? "Đăng nhập" : "Đăng xuất"}
          </button>
        </div>
      </header>
      {menuOpen && (
        <nav class="more-menu" id="more-menu" aria-label="Mục khác">
          {(
            [
              ["daylog", "📝 Nhật ký ngày"],
              ["profiles", "🐣 Hồ sơ bé"],
              ["settings", "⚙️ Cài đặt"],
              ["learning", "🧠 Luyện tư duy"],
            ] as const
          ).map(([target, label]) => (
            <button
              onClick={() => {
                setTab(target);
                setMenuOpen(false);
              }}
            >
              {label}
            </button>
          ))}
        </nav>
      )}
      <div class="top-controls">
        <label class="profile-picker">
          Hồ sơ bé
          <select
            value={profileId}
            onChange={(event) => setProfileId(event.currentTarget.value)}
          >
            {profiles.length ? (
              profiles.map((profile) => (
                <option
                  key={stringValue(profile.id)}
                  value={stringValue(profile.id)}
                >
                  {stringValue(profile.avatarEmoji)} {stringValue(profile.name)}
                </option>
              ))
            ) : (
              <option value="default">Bé của tôi</option>
            )}
          </select>
        </label>
        <button
          class={`sync-chip ${data.sync === "Lỗi" ? "error" : ""}`}
          onClick={() => store?.retry()} disabled={guestMode}
          title={guestMode ? "Dữ liệu chỉ lưu trên trình duyệt này" : data.error || "Chạm để đồng bộ lại"}
        >
          {data.sync === "Lỗi"
            ? "↻ "
            : data.sync === "Đã đồng bộ"
              ? "✓ "
              : "◌ "}
          {data.sync}
        </button>
      </div>
      {guestMode && !guestBannerDismissed && (
        <aside class="guest-banner">
          <span><strong>Chế độ khách.</strong> Đăng nhập để đồng bộ dữ liệu của bé lên tài khoản.</span>
          <button onClick={requestAccountExit}>Đăng nhập</button>
          <button class="text-button" onClick={() => {
            try { localStorage.setItem("kidfocus-guest-banner-dismissed", "yes"); } catch { /* ignore */ }
            setGuestBannerDismissed(true);
          }}>Để sau</button>
        </aside>
      )}
      {data.warning && (
        <aside class="warning">
          <strong>
            Một máy đang dùng bản app cũ — hãy cập nhật để đồng bộ.
          </strong>
          <button onClick={() => store?.reimport().catch(report)}>
            Nhập lại bản cũ
          </button>
        </aside>
      )}
      {notice && (
        <div role="status" class="toast">
          {notice}
          <button aria-label="Đóng thông báo" onClick={() => setNotice("")}>
            ×
          </button>
        </div>
      )}
      {run && tab !== "focus" && (
        <section class="active-focus card" aria-label="Phiên tập trung đang chạy">
          <strong>{stringValue(run.task.name)}</strong>
          <span>{run.paused ? "Đã tạm dừng" : "Đang tập trung"}</span>
          <button class="primary" onClick={() => setTab("focus")}>Quay lại phiên tập trung</button>
        </section>
      )}
      {guestMergePrompt && (
        <section class="modal-backdrop">
          <div class="modal" role="dialog" aria-modal="true" aria-label="Gộp dữ liệu khách vào tài khoản?">
            <h2>Gộp dữ liệu khách vào tài khoản?</h2>
            <p>Trình duyệt này đang có dữ liệu dùng thử (chế độ khách). Gộp theo hồ sơ bé vào tài khoản vừa đăng nhập — dữ liệu mới hơn trên tài khoản sẽ được giữ nguyên.</p>
            <button class="primary" disabled={guestMerging} onClick={() => void mergeGuestIntoAccount()}>
              {guestMerging ? "Đang gộp…" : "Gộp vào tài khoản"}
            </button>
            <button disabled={guestMerging} onClick={() => setGuestMergePrompt(false)}>Để sau</button>
          </div>
        </section>
      )}
      {pendingFocus && (
        <section class="modal-backdrop">
          <div ref={focusDialog} class="modal focus-confirm" role="dialog" aria-modal="true" aria-label="Kết thúc phiên đang chạy?">
            <h2>Kết thúc phiên đang chạy?</h2>
            <p>Phiên “{stringValue(run?.task.name)}” sẽ được lưu là dừng sớm trước khi {pendingFocus === "account" ? "rời tài khoản" : pendingFocus === "stop" ? "kết thúc lượt" : "chuyển hoạt động"}.</p>
            {focusSaveError && <p role="alert">{focusSaveError}</p>}
            <button disabled={savingFocus} data-dismiss-dialog="true" onClick={() => setPendingFocus(null)}>Giữ phiên hiện tại</button>
            <button class="danger" disabled={savingFocus} onClick={confirmFocusExit}>
              {savingFocus ? "Đang lưu…" : "Lưu và kết thúc phiên"}
            </button>
          </div>
        </section>
      )}
      <main>
        {tab === "today" && (
          <Today
            data={data}
            profileId={profileId}
            run={run}
            onFocus={(task) => startFocus(task)}
            onAction={activityAction}
          />
        )}
        {tab === "week" && (
          <Week data={data} profileId={profileId} onWrite={write} onChangeActivity={async (kind, entity, deleted, completions) => {
            if (!store) return false;
            try { await store.changeActivity(kind, entity, deleted, completions); return true; } catch (error) { report(error); return false; }
          }} onToday={async (value) => {
            if (value.useTimer !== false) {
              startFocus({ ...value, id: `free:${value.id}`, isFree: true });
              return true;
            }
            if (!store) return false;
            const now = new Date(), minute = now.getHours() * 60 + now.getMinutes();
            try {
              await store.writeExtra("dayLogs", { id: crypto.randomUUID(), profile_id: profileId, date: dateKey(now),
                task_id: null, name: value.name, category: "OTHER", start_minute: minute, end_minute: minute,
                source: "MANUAL", created_at: Date.now() });
              setNotice("Đã ghi xong hoạt động hôm nay. Lịch tuần vẫn giữ nguyên."); setTab("daylog"); return true;
            } catch (error) { report(error); return false; }
          }} onConvert={async (task, routine) => {
            if (!store) return false;
            try { await store.replaceTaskWithRoutine(task, routine); return true; } catch (error) { report(error); return false; }
          }} />
        )}
        {tab === "focus" && (
          <section class="page">
            <div class="eyebrow">TẬP TRUNG</div>
            <h1>{run ? stringValue(run.task.name) : "Chọn hoạt động"}</h1>
            <p class="muted">
              Trên web không có báo thức khi đóng tab — dùng app để nhắc giờ.
            </p>
            <div class="focus-layout"><div class="focus-main">
            {run ? (
              <>
                <div class="timer" aria-live="off">
                  {durationLabel(
                    Math.max(
                      0,
                      Math.ceil(
                        run.totalSeconds -
                          run.elapsedBefore -
                          (run.paused ? 0 : (tick - run.startedAt) / 1000),
                      ),
                    ),
                  )}
                </div>
                <p class="center">
                  {run.paused ? "Đã tạm dừng" : "Đang tập trung"} ·{" "}
                  {Math.ceil(run.totalSeconds / 60)} phút
                </p>
                <div class="actions center">
                  {run.paused ? (
                    <button class="primary" disabled={savingFocus} onClick={resumeFocus}>
                      Tiếp tục
                    </button>
                  ) : (
                    <button disabled={savingFocus} onClick={pauseFocus}>Tạm dừng</button>
                  )}
                  <button disabled={savingFocus} onClick={() => { if (confirm("Con đã làm xong hoạt động này?")) void finishFocus(true); }}>Xong sớm</button>
                  <button class="danger" disabled={savingFocus} onClick={() => setPendingFocus("stop")}>
                    Dừng sớm
                  </button>
                </div>
              </>
            ) : (
              <>
                <div class="card">
                  <label>
                    Hoạt động
                    <select aria-label="Hoạt động"
                      value={stringValue(selectedTask?.id ?? "")}
                      onChange={(event) => {
                        const item = activities(data, profileId).find(item => stringValue(focusEntity(item).id) === event.currentTarget.value);
                        const task = item ? focusEntity(item) : null;
                        setSelectedTask(task);
                        if (task)
                          setFocusMinutes(
                            numberValue(task.focusDurationMinutes),
                          );
                      }}
                    >
                      <option value="">Chọn hoạt động</option>
                      {activities(data, profileId).filter(item => item.entity.enabled).map(item => (
                        <option value={stringValue(focusEntity(item).id)}>{stringValue(item.entity.emoji)} {item.name} · {occurrenceStatus(item, dateKey(new Date()), data)}</option>
                      ))}
                    </select>
                  </label>
                  <label>
                    Thời lượng phiên (phút)
                    <input
                      type="number"
                      min="1"
                      max="120"
                      value={focusMinutes}
                      onInput={(event) =>
                        setFocusMinutes(Number(event.currentTarget.value))
                      }
                    />
                  </label>
                  <button
                    class="primary full"
                    disabled={
                      !selectedTask || focusMinutes < 1 || focusMinutes > 120
                    }
                    onClick={() =>
                      selectedTask && startFocus(selectedTask, focusMinutes)
                    }
                  >
                    Bắt đầu
                  </button>
                </div>
                {!alive(data.tasks, profileId).length && (
                  <p class="muted">
                    Chưa có hoạt động. Thêm trong mục Lịch trước nhé.
                  </p>
                )}
              </>
            )}
            {"Notification" in window &&
              Notification.permission === "default" && (
                <button
                  class="text-button"
                  onClick={() => Notification.requestPermission()}
                >
                  Cho phép thông báo khi xong
                </button>
              )}
            </div><aside class="focus-side card"><h2>Hoạt động của bé</h2>
              {alive(data.tasks, profileId).filter(row => row.entity.enabled).map(row =>
                <button class="history-row edit-row" key={row.id} disabled={!!run}
                  onClick={() => { setSelectedTask(row.entity); setFocusMinutes(numberValue(row.entity.focusDurationMinutes)); }}>
                  <span class="emoji">{stringValue(row.entity.emoji)}</span>
                  <span><strong>{stringValue(row.entity.name)}</strong><small>{numberValue(row.entity.focusDurationMinutes)} phút</small></span>
                </button>)}
            </aside></div>
          </section>
        )}
        {tab === "history" && <History data={data} profileId={profileId} onDeleteSession={(entity) => write("sessions", entity, true)} />}
        {tab === "daylog" && (
          <DayLogs
            data={data}
            profileId={profileId}
            store={store}
            onNotice={setNotice}
          />
        )}
        {tab === "profiles" && (
          <Profiles
            data={data}
            profileId={profileId}
            store={store}
            guestMode={guestMode}
            onSelect={setProfileId}
            onNotice={setNotice}
          />
        )}
        {tab === "settings" && (
          <Settings data={data} store={store} onNotice={setNotice} />
        )}
        {tab === "learning" && (
          <LearningLink data={data} profileId={profileId} guestMode={guestMode} />
        )}
      </main>
      <nav class="bottom-nav" aria-label="Điều hướng">
        <NavButton
          tab="today"
          current={tab}
          icon="☀️"
          label="Hôm nay"
          onClick={setTab}
        />
        <NavButton
          tab="week"
          current={tab}
          icon="🗓️"
          label="Lịch"
          onClick={setTab}
        />
        <NavButton
          tab="focus"
          current={tab}
          icon="⏱️"
          label="Tập trung"
          onClick={setTab}
        />
        <NavButton
          tab="history"
          current={tab}
          icon="🏅"
          label="Đã xong"
          onClick={setTab}
        />
      </nav>
    </div>
  );
}

function Login({
  auth,
  db,
  notice,
  onError,
  onGuest,
}: {
  auth: Auth;
  db: Firestore | null;
  notice: string;
  onError: (error: unknown) => void;
  onGuest: () => void;
}) {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [trusted, setTrusted] = useState(
    localStorage.getItem("kidfocus-trusted-device") === "yes",
  );
  const [hasGuestData] = useState(() => localStorage.getItem(GUEST_DATA_KEY) !== null);
  async function submit(event: Event) {
    event.preventDefault();
    setBusy(true);
    try {
      await loginEmail(auth, email.trim(), password);
    } catch (error) {
      onError(error);
    } finally {
      setBusy(false);
    }
  }
  return (
    <main class="login">
      <div class="login-top">
        <div class="brand">
          <span class="mark">K</span> KidFocus
        </div>
        <a class="install-pill" href="/cai-app/" data-umami-event="install_click"><span aria-hidden="true">📲</span> Cài app</a>
      </div>
      <section class="login-card">
        <div class="eyebrow">CÙNG CON BẮT ĐẦU</div>
        <h1>Lịch sinh hoạt rõ ràng hơn mỗi ngày</h1>
        <p class="muted">Đăng nhập để đồng bộ, hoặc dùng thử trên máy này.</p>
        <button class="guest-entry full" onClick={onGuest}>
          {hasGuestData ? "Tiếp tục chế độ khách" : "Dùng thử không cần đăng nhập"}
        </button>
        <p class="guest-note">Dữ liệu khách chỉ ở trình duyệt này; ai dùng chung máy cũng có thể xem. Xóa dữ liệu trình duyệt sẽ mất dữ liệu; khi đăng nhập, web sẽ hỏi có gộp dữ liệu khách vào tài khoản không.</p>
        {notice && (
          <p role="alert" class="error-text">
            {notice}
          </p>
        )}
        <form onSubmit={submit}>
          <label>
            Email
            <input
              type="email"
              required
              autocomplete="email"
              value={email}
              onInput={(event) => setEmail(event.currentTarget.value)}
            />
          </label>
          <label>
            Mật khẩu
            <input
              type="password"
              required
              autocomplete="current-password"
              value={password}
              onInput={(event) => setPassword(event.currentTarget.value)}
            />
          </label>
          <button class="primary full" disabled={busy}>
            Đăng nhập
          </button>
        </form>
        <button
          class="google full"
          onClick={() => loginGoogle(auth).catch(onError)}
        >
          Tiếp tục với Google
        </button>
        <button
          class="text-button full"
          onClick={() => {
            if (!email.trim()) {
              onError(new Error("Nhập email trước để đặt lại mật khẩu."));
              return;
            }
            resetPassword(auth, email.trim())
              .then(() => onError(new Error("Đã gửi email đặt lại mật khẩu.")))
              .catch(onError);
          }}
        >
          Quên mật khẩu?
        </button>
        <label class="trust">
          <input
            type="checkbox"
            checked={trusted}
            onChange={async (event) => {
              const value = event.currentTarget.checked;
              setTrusted(value);
              localStorage.setItem(
                "kidfocus-trusted-device",
                value ? "yes" : "no",
              );
              try {
                if (!value && db) await clearPrivateCache(db);
                location.reload();
              } catch (error) { onError(error); }
            }}
          />{" "}
          Đây là máy của tôi — lưu dữ liệu để dùng khi mất mạng
        </label>
        <p class="shared-note">
          Dùng máy chung? Để ô trên tắt và nhớ đăng xuất sau khi dùng. Dữ liệu
          chỉ mở với tài khoản của bạn.
        </p>
      </section>
    </main>
  );
}

function NavButton({
  tab,
  current,
  icon,
  label,
  onClick,
}: {
  tab: Tab;
  current: Tab;
  icon: string;
  label: string;
  onClick: (tab: Tab) => void;
}) {
  return (
    <button
      aria-current={tab === current ? "page" : undefined}
      onClick={() => onClick(tab)}
    >
      <span aria-hidden="true">{icon}</span>
      <small>{label}</small>
    </button>
  );
}

function Today({ data, profileId, run, onFocus, onAction }: {
  data: DataState; profileId: string; run: FocusRun | null;
  onFocus: (task: Entity) => void;
  onAction: (item: ReturnType<typeof activity>, action: "done" | "skip" | "undo") => Promise<boolean>;
}) {
  const today = new Date(), key = dateKey(today);
  const items = activities(data, profileId).filter(item => onDate(item, today));
  const core = coreRules as { streakFromCompletions(rows: unknown[], todayISO: string): number };
  const streak = core.streakFromCompletions(data.completions, key);
  const [busy, setBusy] = useState<string | null>(null);
  async function act(item: ReturnType<typeof activity>, action: "done" | "skip" | "undo") {
    if (busy) return;
    setBusy(item.key); try { await onAction(item, action); } finally { setBusy(null); }
  }
  return <section class="page">
    <div class="eyebrow">HÔM NAY · {labelDate(today).toLocaleUpperCase("vi-VN")}</div>
    <h1>Việc của con hôm nay</h1>
    <p class="muted">Chọn hoạt động theo nhịp của con; lịch chỉ là gợi ý.</p>
    <p class="muted" data-testid="today-streak">Chuỗi {streak} ngày</p>
    <div class="timeline">{items.map(item => {
      const e = item.entity;
      const status = occurrenceStatus(item, key, data, run);
      const done = status === "✓ Đã hoàn thành", skipped = status === "Bỏ qua hôm nay";
      const focus = focusEntity(item);
      const running = status === "Đang làm" || status === "Tạm dừng";
      return <article class="timeline-item" key={item.key}>
        <span class="when">{timeLabel(item.minute)}</span>
        <div class="task-card">
          <div class="task-heading"><span class="emoji">{stringValue(e.emoji)}</span><div><strong>{item.name}</strong>
            <small>{status}</small><small>{item.timer ? `${item.timer} phút · Có đồng hồ` : "Không dùng đồng hồ"}</small>
          </div></div>
          <div class="actions">
            {item.timer && !skipped && <button class="primary" onClick={() => onFocus(focus)}>{running ? "Quay lại phiên tập trung" : done ? "Làm thêm lần nữa" : "Bắt đầu tập trung"}</button>}
            {!done && !skipped && !running && <button disabled={busy != null} onClick={() => void act(item, "done")}>Hoàn thành</button>}
            {!done && !running && <button disabled={busy != null} onClick={() => void act(item, skipped ? "undo" : "skip")}>{skipped ? "Hoàn tác bỏ qua" : "Bỏ qua hôm nay"}</button>}
          </div>
        </div>
      </article>;
    })}</div>
    {!items.length && <p class="empty card">🌱 Chưa có hoạt động hôm nay. Mở Lịch để thêm nhé.</p>}
  </section>;
}

function Week({
  data,
  profileId,
  onWrite, onConvert, onToday, onChangeActivity,
}: {
  data: DataState;
  profileId: string;
  onConvert: (task: Entity, routine: Entity) => Promise<boolean>;
  onToday: (value: Entity) => Promise<boolean>;
  onChangeActivity: (kind: "tasks" | "routines", entity: Entity, deleted: boolean, completions: Entity[]) => Promise<boolean>;
  onWrite: (name: "tasks" | "routines", entity: Entity, deleted?: boolean) => Promise<boolean>;
}) {
  const [editTask, setEditTask] = useState<Entity | null>(null);
  const [editRoutine, setEditRoutine] = useState<Entity | null>(null);
  const [weekShift, setWeekShift] = useState(0);
  const [adjusting, setAdjusting] = useState(false);
  const [merging, setMerging] = useState<string | null>(null);
  const [deleted, setDeleted] = useState<{ kind: "tasks" | "routines"; entity: Entity; completions: Entity[] } | null>(null);
  const [undoBusy, setUndoBusy] = useState(false);
  const start = monday(new Date());
  start.setDate(start.getDate() + weekShift * 7);
  const days = Array.from({ length: 7 }, (_, i) => {
    const day = new Date(start);
    day.setDate(day.getDate() + i);
    return day;
  });
  const scheduledHours = [
    ...alive(data.tasks, profileId).map(row => numberValue(row.entity.hour)),
    ...alive(data.routines, profileId).map(row => Math.floor(numberValue(row.entity.deadlineMinutes) / 60)),
  ].filter(hour => Number.isInteger(hour) && hour >= 0 && hour <= 23);
  const firstHour = Math.min(6, ...scheduledHours);
  const lastHour = Math.max(22, ...scheduledHours);
  const hours = Array.from({ length: lastHour - firstHour + 1 }, (_, index) => firstHour + index);
  return (
    <section class="page week-page" onKeyDown={event => {
      if ((event.target as HTMLElement).closest("input, select, textarea, [role='dialog']")) return;
      if (event.key === "ArrowLeft") { setWeekShift(value => value - 1); event.preventDefault(); }
      if (event.key === "ArrowRight") { setWeekShift(value => value + 1); event.preventDefault(); }
    }}>
      <div class="eyebrow">LỊCH TUẦN CHUNG</div>
      <h1>Mỗi tuần một nhịp</h1>
      <p class="muted">Lịch này lặp lại cho mọi tuần.</p>
      <div class="actions"><button class="primary" aria-expanded={adjusting} onClick={() => setAdjusting(value => !value)}>Điều chỉnh lịch</button>
        <button onClick={() => setEditTask(blankTask(profileId))}>+ Thêm hoạt động</button></div>
      {adjusting && <section class="card" aria-label="Điều chỉnh lịch">
        <h2>Điều chỉnh lịch</h2><p>Thêm, sửa hoặc tắt từng hoạt động ngay tại đây.</p>
        {activities(data, profileId).map(item => <button class="mini-item" key={item.key} onClick={() => item.kind === "tasks" ? setEditTask({ ...item.entity }) : setEditRoutine({ ...item.entity })}>
          {timeLabel(item.minute)} · {item.name} · {item.entity.enabled ? "Đang dùng" : "Đã tắt"}
        </button>)}
        {duplicatePairs(activities(data, profileId)).map((pair: { keep: ReturnType<typeof activity>; redundant: ReturnType<typeof activity> }) => <div class="card" key={pair.redundant.key}>
          <p>“{pair.keep.name}” có hai mục cùng giờ và ngày lặp.</p>
          <button disabled={merging != null} onClick={async () => {
            if (!confirm(`Gộp “${pair.keep.name}”? Giữ hoạt động có đồng hồ, tắt mục trùng và giữ toàn bộ lịch sử.`)) return;
            setMerging(pair.redundant.key);
            try { await onWrite("routines", { ...pair.redundant.entity, enabled: false }); } finally { setMerging(null); }
          }}>Gộp mục trùng, giữ lịch sử</button>
        </div>)}
      </section>}
      {deleted && <div class="card" role="status">Đã xoá “{stringValue(deleted.entity.name ?? deleted.entity.title)}” khỏi lịch.
        <button disabled={undoBusy} onClick={async () => {
          setUndoBusy(true);
          try { if (await onChangeActivity(deleted.kind, deleted.entity, false, deleted.completions)) setDeleted(null); } finally { setUndoBusy(false); }
        }}>Hoàn tác xoá</button></div>}
      <div class="week-arrows">
        <button
          onClick={() => setWeekShift((value) => value - 1)}
          aria-label="Tuần trước"
        >
          ←
        </button>
        <strong>
          {dateKey(start)} – {dateKey(days[6])}
        </strong>
        <button
          onClick={() => setWeekShift((value) => value + 1)}
          aria-label="Tuần sau"
        >
          →
        </button>
      </div>
      <div class="week-grid">
        {days.map((day, index) => (
          <article class="day-card" key={dateKey(day)}>
            <h2>
              {DAY_LABELS[day.getDay()]} <span>{day.getDate()}</span>
            </h2>
            {activities(data, profileId).filter(item => onDate(item, day)).map(item => (
              <button class="mini-item" key={item.key} onClick={() => item.kind === "tasks" ? setEditTask({ ...item.entity }) : setEditRoutine({ ...item.entity })}>
                <span>{timeLabel(item.minute)} {stringValue(item.entity.emoji)}</span><strong>{item.name}</strong>
                <small>{item.timer ? `${item.timer} phút` : "Không đồng hồ"}</small>
              </button>
            ))}
            {!activities(data, profileId).some(item => onDate(item, day)) && <p class="empty-day">Nghỉ ngơi</p>}
          </article>
        ))}
      </div>
      <div class="week-time-grid" aria-label="Lịch tuần theo giờ">
        <div class="week-corner">Giờ</div>
        {days.map(day => <div class="week-day-heading" key={dateKey(day)}>{DAY_LABELS[day.getDay()]} <strong>{day.getDate()}</strong></div>)}
        {hours.map(hour => <Fragment key={hour}>
          <div class="week-hour-heading">{timeLabel(hour * 60)}</div>
          {days.map(day => {
            const items = activities(data, profileId).filter(item => onDate(item, day) && Math.floor(item.minute / 60) === hour);
            return <div class="week-hour-cell" key={`${dateKey(day)}-${hour}`}>
              {items.map(item => <button class="mini-item" key={item.key} onClick={() => item.kind === "tasks" ? setEditTask({ ...item.entity }) : setEditRoutine({ ...item.entity })}>
                <span>{timeLabel(item.minute)} {stringValue(item.entity.emoji)}</span><strong>{item.name}</strong>
              </button>)}
              <button class="week-add" aria-label={`Thêm hoạt động ${DAY_LABELS[day.getDay()]} lúc ${timeLabel(hour * 60)}`}
                onClick={() => setEditTask({ ...blankTask(profileId), hour, minute: 0, daysOfWeek: String(day.getDay() + 1) })}>+</button>
            </div>;
          })}
        </Fragment>)}
      </div>

      {editTask && (
        <TaskForm
          value={editTask}
          onToday={data.tasks.some(row => row.entity.id === editTask.id) ? undefined : onToday}
          onClose={() => setEditTask(null)}
          onSave={async (value) => {
            if (value.useTimer === false) {
              // One transaction keeps the replacement and original reminder state together.
              const replacement = { ...blankRoutine(profileId), id: value.replacementId, title: value.name, emoji: value.emoji,
                deadlineMinutes: numberValue(value.hour) * 60 + numberValue(value.minute),
                repeatDaysMask: stringValue(value.daysOfWeek).split(",").map(Number).reduce((mask, day) => mask | (1 << ((day === 1 ? 7 : day - 1) - 1)), 0), enabled: value.enabled };
              if (!await onConvert(value, replacement)) return false;
            } else if (!await onWrite("tasks", value)) return false;
            setEditTask(null); return true;
          }}
          onDelete={async (value) => {
            const original = data.tasks.find(row => row.entity.id === value.id)?.entity;
            if (!original || !await onChangeActivity("tasks", original, true, [])) return false;
            setDeleted({ kind: "tasks", entity: original, completions: [] }); setEditTask(null); return true;
          }}
        />
      )}
      {editRoutine && (
        <RoutineForm
          value={editRoutine}
          onClose={() => setEditRoutine(null)}
          onSave={async (value) => {
            if (!await onWrite("routines", value)) return false;
            setEditRoutine(null); return true;
          }}
          onDelete={async (value) => {
            const original = data.routines.find(row => row.entity.id === value.id)?.entity;
            const completions = data.completions.filter(row => row.entity.routineId === value.id).map(row => row.entity);
            if (!original || !await onChangeActivity("routines", original, true, completions)) return false;
            setDeleted({ kind: "routines", entity: original, completions }); setEditRoutine(null); return true;
          }}
        />
      )}
    </section>
  );
}

function DayCheckboxes({
  selected,
  onChange,
}: {
  selected: number[];
  onChange: (days: number[]) => void;
}) {
  return (
    <fieldset class="days">
      <legend>Ngày lặp</legend>
      {DAY_LABELS.map((day, index) => (
        <label key={day}>
          <input
            type="checkbox"
            checked={selected.includes(index + 1)}
            onChange={(event) => {
              const days = event.currentTarget.checked
                ? [...selected, index + 1]
                : selected.filter((value) => value !== index + 1);
              onChange(days.sort());
            }}
          />
          {day}
        </label>
      ))}
    </fieldset>
  );
}
function useActivityDialog(onClose: () => void) {
  const ref = useRef<HTMLElement>(null);
  const close = useRef(onClose); close.current = onClose;
  useLayoutEffect(() => {
    const previous = document.activeElement as HTMLElement | null;
    const root = ref.current;
    const focusables = () => Array.from(root?.querySelectorAll<HTMLElement>("button:not(:disabled), input:not(:disabled), select:not(:disabled), [tabindex='0']") ?? []).filter(node => node.getClientRects().length > 0);
    focusables()[0]?.focus();
    function keydown(event: KeyboardEvent) {
      if (event.key === "Escape") { event.preventDefault(); close.current(); }
      if (event.key !== "Tab") return;
      const list = focusables(), first = list[0], last = list[list.length - 1];
      if (event.shiftKey && document.activeElement === first) { last?.focus(); event.preventDefault(); }
      else if (!event.shiftKey && document.activeElement === last) { first?.focus(); event.preventDefault(); }
    }
    root?.addEventListener("keydown", keydown);
    return () => { root?.removeEventListener("keydown", keydown); previous?.focus(); };
  }, []);
  return ref;
}
function TaskForm({
  value,
  onClose,
  onSave,
  onDelete, onToday,
}: {
  value: Entity;
  onClose: () => void;
  onSave: (value: Entity) => Promise<boolean>;
  onDelete: (value: Entity) => Promise<boolean>;
  onToday?: (value: Entity) => Promise<boolean>;
}) {
  const [draft, setDraft] = useState({ ...value, useTimer: true, replacementId: reference.newId() } as Entity);
  const [scope, setScope] = useState("weekly");
  const [saving, setSaving] = useState(false);
  const [saveError, setSaveError] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const close = () => { if (!saving) onClose(); };
  const dialogRef = useActivityDialog(close);
  const days = stringValue(draft.daysOfWeek)
    .split(",")
    .map(Number)
    .filter(Boolean);
  const update = (key: string, value: unknown) =>
    setDraft((old) => ({ ...old, [key]: value }));
  const scheduled = timeLabel(
    numberValue(draft.hour) * 60 + numberValue(draft.minute),
  );
  return (
    <div class="modal-backdrop" onClick={close}>
      <section
        class="modal"
        ref={dialogRef}
        role="dialog"
        aria-modal="true"
        aria-label="Hoạt động"
        onClick={(event) => event.stopPropagation()}
      >
        <div class="modal-top">
          <h2>Hoạt động</h2>
          <button aria-label="Đóng" onClick={close}>
            ×
          </button>
        </div>
        <form
          onSubmit={async (event) => {
            event.preventDefault();
            if (scope === "weekly" && !days.length) return;
            if (saving) return;
            if (scope === "weekly" && draft.useTimer === false && !confirm("Lưu hoạt động không dùng đồng hồ? Nếu là mục cũ, bản có đồng hồ sẽ được tắt và lịch sử vẫn giữ nguyên.")) return;
            setSaving(true); try {
              if (scope === "today" && onToday) { if (await onToday(draft)) onClose(); }
              else setSaveError(!await onSave(draft));
            } finally { setSaving(false); }
          }}
        >
          {onToday && <label>Áp dụng cho
            <select value={scope} onChange={event => setScope(event.currentTarget.value)}>
              <option value="weekly">Lặp hằng tuần</option><option value="today">Chỉ hôm nay</option>
            </select>
          </label>}
          {scope === "today" && <p>Một lần hôm nay: bắt đầu phiên hoặc ghi xong, không thêm vào lịch tuần.</p>}
          <label>
            Tên hoạt động
            <input
              maxlength={80}
              required
              value={stringValue(draft.name)}
              onInput={(event) => update("name", event.currentTarget.value)}
            />
          </label>
          <div class="form-row">
            <label>
              Loại
              <select
                value={stringValue(draft.taskType)}
                onChange={(event) => {
                  const type = TASK_TYPES.find(
                    (item) => item[0] === event.currentTarget.value,
                  );
                  setDraft((old) => ({
                    ...old,
                    taskType: type?.[0] ?? "CUSTOM",
                    emoji: type?.[2] ?? "⭐",
                    isCustom: type?.[0] === "CUSTOM",
                  }));
                }}
              >
                {TASK_TYPES.map(([key, name]) => (
                  <option value={key}>{name}</option>
                ))}
              </select>
            </label>
            {scope === "weekly" && <label>
              Giờ bắt đầu
              <input
                type="time"
                required
                value={scheduled}
                onInput={(event) => {
                  const [hour, minute] = event.currentTarget.value
                    .split(":")
                    .map(Number);
                  setDraft((old) => ({ ...old, hour, minute }));
                }}
              />
            </label>}
          </div>
          <label class="inline"><input type="checkbox" checked={Boolean(draft.useTimer)} onChange={event => update("useTimer", event.currentTarget.checked)} />Có dùng đồng hồ</label>
          {draft.useTimer !== false && <>
          <div class="form-row">
            <label>
              Tập trung (phút)
              <input
                type="number"
                min="5"
                max="120"
                required
                value={numberValue(draft.focusDurationMinutes)}
                onInput={(event) =>
                  update(
                    "focusDurationMinutes",
                    Number(event.currentTarget.value),
                  )
                }
              />
            </label>
            {scope === "weekly" && <label>
              Nghỉ (phút)
              <input
                type="number"
                min="1"
                max="30"
                required
                value={numberValue(draft.breakDurationMinutes)}
                onInput={(event) =>
                  update(
                    "breakDurationMinutes",
                    Number(event.currentTarget.value),
                  )
                }
              />
            </label>}
          </div>
          </>}
          {scope === "weekly" && <>
          <DayCheckboxes
            selected={days}
            onChange={(value) => update("daysOfWeek", value.join(","))}
          />
          <label class="inline">
            <input
              type="checkbox"
              checked={Boolean(draft.enabled)}
              onChange={(event) =>
                update("enabled", event.currentTarget.checked)
              }
            />{" "}
            Đang dùng
          </label>
          </>}
          {saveError && <p role="alert">Chưa lưu được hoạt động. Nội dung vẫn giữ ở đây; hãy thử lại.</p>}
          <div class="actions">
            <button class="primary" disabled={scope === "weekly" && !days.length || saving}>
              {scope === "today" ? draft.useTimer === false ? "Hoàn thành hôm nay" : "Bắt đầu hôm nay" : "Lưu hoạt động"}
            </button>
            <button type="button" onClick={close}>
              Huỷ
            </button>
          </div>
        </form>
        <button
          class="text-button danger-text"
          disabled={saving}
          onClick={async () => {
            if (!confirmDelete) { setConfirmDelete(true); return; }
            setSaving(true); try { setSaveError(!await onDelete(draft)); } finally { setSaving(false); }
          }}
        >
          {confirmDelete ? `Xác nhận xoá “${stringValue(draft.name ?? draft.title)}” khỏi lịch mọi tuần` : "Xoá hoạt động"}
        </button>
      </section>
    </div>
  );
}
function RoutineForm({
  value,
  onClose,
  onSave,
  onDelete,
}: {
  value: Entity;
  onClose: () => void;
  onSave: (value: Entity) => Promise<boolean>;
  onDelete: (value: Entity) => Promise<boolean>;
}) {
  const [draft, setDraft] = useState(value);
  const [saving, setSaving] = useState(false);
  const [saveError, setSaveError] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const close = () => { if (!saving) onClose(); };
  const dialogRef = useActivityDialog(close);
  const selected = Array.from({ length: 7 }, (_, i) => i + 1).filter(
    (calendarDay) => {
      const iso = calendarDay === 1 ? 7 : calendarDay - 1;
      return (numberValue(draft.repeatDaysMask) & (1 << (iso - 1))) !== 0;
    },
  );
  const update = (key: string, value: unknown) =>
    setDraft((old) => ({ ...old, [key]: value }));
  return (
    <div class="modal-backdrop" onClick={close}>
      <section
        class="modal"
        ref={dialogRef}
        role="dialog"
        aria-modal="true"
        aria-label="Hoạt động"
        onClick={(event) => event.stopPropagation()}
      >
        <div class="modal-top">
          <h2>Hoạt động</h2>
          <button aria-label="Đóng" onClick={close}>
            ×
          </button>
        </div>
        <form
          onSubmit={async (event) => {
            event.preventDefault();
            if (!selected.length) return;
            if (saving) return;
            setSaving(true); try { setSaveError(!await onSave(draft)); } finally { setSaving(false); }
          }}
        >
          <label>
            Tên hoạt động
            <input
              maxlength={80}
              required
              value={stringValue(draft.title)}
              onInput={(event) => update("title", event.currentTarget.value)}
            />
          </label>
          <div class="form-row">
            <label>
              Biểu tượng
              <input
                maxlength={8}
                value={stringValue(draft.emoji)}
                onInput={(event) => update("emoji", event.currentTarget.value)}
              />
            </label>
            <label>
              Giờ bắt đầu
              <input
                type="time"
                required
                value={timeLabel(numberValue(draft.deadlineMinutes))}
                onInput={(event) => {
                  const [hour, minute] = event.currentTarget.value
                    .split(":")
                    .map(Number);
                  update("deadlineMinutes", hour * 60 + minute);
                }}
              />
            </label>
          </div>
          <label class="inline"><input type="checkbox" checked={draft.linkedTimerMinutes != null} onChange={event => update("linkedTimerMinutes", event.currentTarget.checked ? 25 : null)} />Có dùng đồng hồ</label>
          <div class="form-row">
            <label>
              Nhắc trước (phút)
              <input
                type="number"
                min="0"
                max="180"
                required
                value={numberValue(draft.reminderMinutesBefore)}
                onInput={(event) =>
                  update(
                    "reminderMinutesBefore",
                    Number(event.currentTarget.value),
                  )
                }
              />
            </label>
            {draft.linkedTimerMinutes != null && <label>
              Đồng hồ (phút)
              <input
                type="number"
                min="5"
                max="120"
                value={
                  draft.linkedTimerMinutes == null
                    ? ""
                    : numberValue(draft.linkedTimerMinutes)
                }
                onInput={(event) =>
                  update(
                    "linkedTimerMinutes",
                    event.currentTarget.value
                      ? Number(event.currentTarget.value)
                      : null,
                  )
                }
              />
            </label>}
          </div>
          <DayCheckboxes
            selected={selected}
            onChange={(days) =>
              update(
                "repeatDaysMask",
                days.reduce(
                  (mask, day) => mask | (1 << ((day === 1 ? 7 : day - 1) - 1)),
                  0,
                ),
              )
            }
          />
          <label class="inline">
            <input
              type="checkbox"
              checked={Boolean(draft.enabled)}
              onChange={(event) =>
                update("enabled", event.currentTarget.checked)
              }
            />{" "}
            Đang dùng
          </label>
          {saveError && <p role="alert">Chưa lưu được hoạt động. Nội dung vẫn giữ ở đây; hãy thử lại.</p>}
          <div class="actions">
            <button class="primary" disabled={!selected.length || saving}>
              Lưu việc
            </button>
            <button type="button" onClick={close}>
              Huỷ
            </button>
          </div>
        </form>
        <button
          class="text-button danger-text"
          disabled={saving}
          onClick={async () => {
            if (!confirmDelete) { setConfirmDelete(true); return; }
            setSaving(true); try { setSaveError(!await onDelete(draft)); } finally { setSaving(false); }
          }}
        >
          {confirmDelete ? "Xác nhận xoá việc" : "Xoá việc"}
        </button>
      </section>
    </div>
  );
}

function History({ data, profileId, onDeleteSession }: { data: DataState; profileId: string; onDeleteSession: (entity: Entity) => Promise<boolean> }) {
  const today = new Date();
  const first = monday(today);
  const end = new Date(first);
  end.setDate(end.getDate() + 7);
  const sessions = alive(data.sessions, profileId)
    .filter((row) => row.entity.isFocus)
    .sort(
      (a, b) =>
        numberValue(b.entity.timestampMillis) -
        numberValue(a.entity.timestampMillis),
    );
  const bars = Array.from({ length: 7 }, (_, index) => {
    const date = new Date(first);
    date.setDate(date.getDate() + index);
    const next = new Date(date);
    next.setDate(next.getDate() + 1);
    const core = coreRules as { focusMinutes(rows: { durationSeconds?: unknown; isFocus?: unknown }[]): number };
    return core.focusMinutes(
      sessions
        .filter(
          (row) =>
            numberValue(row.entity.timestampMillis) >= date.getTime() &&
            numberValue(row.entity.timestampMillis) < next.getTime(),
        )
        .map((row) => row.entity),
    );
  });
  const max = Math.max(1, ...bars);
  const routineMap = new Map(
    alive(data.routines, profileId).map((row) => [
      numberValue(row.entity.id),
      stringValue(row.entity.title),
    ]),
  );
  const completed = data.completions
    .filter((row) => routineMap.has(numberValue(row.entity.routineId)))
    .map((row) => ({
      key: `completion:${row.id}`,
      title:
        routineMap.get(numberValue(row.entity.routineId)) ?? "Việc hằng ngày",
      time: numberValue(row.entity.completedAtMillis),
      detail: row.entity.status === "ON_TIME" ? "Đúng giờ" : "Hoàn thành",
    }));
  const entries: { key: string; title: string; time: number; detail: string; sessionEntity?: Entity }[] = [
    ...sessions.map((row) => ({
      key: `session:${row.id}`, title: stringValue(row.entity.taskTitle || "Tập trung"),
      time: numberValue(row.entity.timestampMillis),
      detail: `${Math.floor(numberValue(row.entity.durationSeconds) / 60)} phút · ${row.entity.completed ? "Hoàn thành" : "Dừng sớm"}`,
      sessionEntity: row.entity as Entity,
    })),
    ...completed,
    ...data.dayLogs.filter(row => !row.deleted && row.entity.profile_id === profileId && row.entity.source === "MANUAL" && row.entity.category !== "ROUTINE" && row.entity.end_minute != null).map(row => ({
      key: `actual:${row.id}`, title: stringValue(row.entity.name), time: numberValue(row.entity.created_at), detail: "Hoàn thành · Không tính phút tập trung",
    })),
  ].sort((a, b) => b.time - a.time);
  return (
    <section class="page history-page">
      <div class="eyebrow">NHÌN LẠI MỖI TUẦN</div>
      <h1>Đã hoàn thành</h1>
      <div class="history-layout"><div class="history-chart"><div class="stats">
        <div>
          <strong>{bars.reduce((a, b) => a + b, 0)}</strong>
          <span>phút tuần này</span>
        </div>
        <div>
          <strong>
            {
              sessions.filter(
                (row) =>
                  numberValue(row.entity.timestampMillis) >= first.getTime() &&
                  numberValue(row.entity.timestampMillis) < end.getTime(),
              ).length
            }
          </strong>
          <span>lượt tập trung</span>
        </div>
      </div>
      <div class="card">
        <h2>7 ngày gần đây</h2>
        <div class="bars">
          {bars.map((minutes, index) => (
            <div class="bar-cell" key={index}>
              <span>{minutes ? `${minutes}′` : ""}</span>
              <div class="bar-track">
                <div
                  style={{
                    height: `${Math.max(minutes ? 8 : 0, (minutes / max) * 100)}%`,
                  }}
                />
              </div>
              <small>{DAY_LABELS[(index + 1) % 7]}</small>
            </div>
          ))}
        </div>
      </div>
      </div><div class="history-detail"><h2>Nhật ký</h2>
      {entries.length ? (
        <div class="history-list">
          {entries.map((entry) => (
            <article class="history-row" key={entry.key}>
              <span class="history-icon">✓</span>
              <div>
                <strong>{entry.title}</strong>
                <small>
                  {new Date(entry.time).toLocaleString("vi-VN")} ·{" "}
                  {entry.detail}
                </small>
              </div>
              {entry.key.startsWith("session:") && entry.sessionEntity && (
                <button
                  class="text-button danger-text"
                  aria-label={`Xoá mục ${entry.title}`}
                  onClick={() => { if (confirm(`Xoá “${entry.title}” khỏi nhật ký?`)) void onDeleteSession(entry.sessionEntity!); }}
                >✕</button>
              )}
            </article>
          ))}
        </div>
      ) : (
        <div class="empty card">
          Chưa có lượt nào. Bắt đầu một hoạt động để lưu vào đây.
        </div>
      )}</div></div>
    </section>
  );
}

render(<App />, document.getElementById("app")!);
