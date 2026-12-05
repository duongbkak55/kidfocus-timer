/* KidFocus app shell service worker (R4).
 * Scope /app/. Offline tối thiểu: app shell + các trang đã mở gần đây.
 * Push: nhận từ Cloud Functions (web-push), hiển thị và điều hướng khi chạm.
 */
const CACHE = "kidfocus-app-v1";
const SHELL = [
  "/app/",
  "/app/index.html",
  "/app/manifest.webmanifest",
  "/app/icon-512.png",
  "/app/favicon.svg",
  "/app/apple-touch-icon.png",
];

self.addEventListener("install", (event) => {
  event.waitUntil(
    caches.open(CACHE).then((cache) => cache.addAll(SHELL)).then(() => self.skipWaiting()),
  );
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener("fetch", (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== "GET" || url.origin !== self.location.origin) return;
  if (event.request.mode === "navigate") {
    // Network-first for pages so fresh content wins; cache keeps the last opened page offline.
    event.respondWith(
      fetch(event.request)
        .then((response) => {
          const copy = response.clone();
          caches.open(CACHE).then((cache) => cache.put(event.request, copy));
          return response;
        })
        .catch(() => caches.match(event.request).then((hit) => hit || caches.match("/app/index.html"))),
    );
    return;
  }
  if (url.pathname.startsWith("/app/assets/") || url.pathname.startsWith("/app/tuduy/")) {
    // Static built assets: cache-first, warm the cache on miss.
    event.respondWith(
      caches.match(event.request).then((hit) => hit || fetch(event.request).then((response) => {
        const copy = response.clone();
        caches.open(CACHE).then((cache) => cache.put(event.request, copy));
        return response;
      })),
    );
  }
});

self.addEventListener("push", (event) => {
  let data = {};
  try { data = event.data ? event.data.json() : {}; } catch { data = { title: "KidFocus", body: event.data ? event.data.text() : "" }; }
  const title = data.title || "KidFocus";
  const options = {
    body: data.body || "",
    icon: "/app/icon-512.png",
    badge: "/app/icon-512.png",
    tag: data.tag || "kidfocus-reminder",
    data: { url: data.url || "/app/" },
  };
  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  const target = (event.notification.data && event.notification.data.url) || "/app/";
  event.waitUntil(
    self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((clients) => {
      for (const client of clients) {
        if (client.url.startsWith(self.location.origin) && "focus" in client) {
          client.navigate(target);
          return client.focus();
        }
      }
      return self.clients.openWindow(target);
    }),
  );
});
