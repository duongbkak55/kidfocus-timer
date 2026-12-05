// R4 step 2 — web push subscription (web app side).
// VAPID PUBLIC key only — the private key lives solely in Functions secrets (never committed).
import type { PushSubscriptionJSON } from "./cloud";

export const VAPID_PUBLIC_KEY =
  "BDLqk6GWzQcNSv-G3LW5ulalpMo3dQQOLX3x33Vj0S_DWMGmENDJF6Zhn8dFsq2nG8JFTdtx-ySzBPdZ0Fs71tk";

function urlBase64ToUint8Array(base64: string): Uint8Array<ArrayBuffer> {
  const padding = "=".repeat((4 - (base64.length % 4)) % 4);
  const raw = atob(base64.replace(/-/g, "+").replace(/_/g, "/") + padding);
  const bytes = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
  return bytes;
}

/**
 * Ask permission and subscribe the app-shell service worker to push.
 * Returns the subscription JSON to persist, or null when unsupported/denied.
 */
export async function subscribePush(): Promise<PushSubscriptionJSON | null> {
  if (
    !("serviceWorker" in navigator) ||
    !("PushManager" in window) ||
    !("Notification" in window)
  )
    return null;
  const permission = await Notification.requestPermission();
  if (permission !== "granted") return null;
  const registration = await navigator.serviceWorker.ready;
  const existing = await registration.pushManager.getSubscription();
  const subscription =
    existing ??
    (await registration.pushManager.subscribe({
      userVisibleOnly: true,
      applicationServerKey: urlBase64ToUint8Array(VAPID_PUBLIC_KEY),
    }));
  const json = subscription.toJSON();
  if (!json.endpoint || !json.keys?.p256dh || !json.keys?.auth) return null;
  return {
    endpoint: json.endpoint,
    keys: { p256dh: json.keys.p256dh, auth: json.keys.auth },
  };
}
