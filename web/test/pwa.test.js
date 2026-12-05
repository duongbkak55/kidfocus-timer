// R4 step 1: PWA — manifest + service worker + offline app shell for /app/.
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const { chromium } = require('playwright-core');

const root = path.resolve(__dirname, '../..');
const dist = path.join(root, 'web/dist');
const appDir = path.join(dist, 'app');

test('built app ships manifest, icons and service worker, and index links the manifest', () => {
  const index = fs.readFileSync(path.join(appDir, 'index.html'), 'utf8');
  assert.match(index, /<link rel="manifest" href="\/app\/manifest\.webmanifest"/);
  const manifest = JSON.parse(fs.readFileSync(path.join(appDir, 'manifest.webmanifest'), 'utf8'));
  assert.equal(manifest.display, 'standalone');
  assert.equal(manifest.start_url, '/app/');
  assert.ok(manifest.icons.some((i) => i.sizes === '512x512' && fs.existsSync(path.join(appDir, i.src.replace('/app/', '')))));
  const sw = fs.readFileSync(path.join(appDir, 'sw.js'), 'utf8');
  assert.match(sw, /addEventListener\("install"/);
  assert.match(sw, /addEventListener\("push"/);
  assert.match(sw, /addEventListener\("notificationclick"/);
  // The app shell registers the worker and captures the install prompt.
  const mainSrc = fs.readFileSync(path.join(root, 'web/app/src/main.tsx'), 'utf8');
  assert.match(mainSrc, /serviceWorker\.register\("\/app\/sw\.js"\)/);
  assert.match(mainSrc, /beforeinstallprompt/);
});

test('real Chromium registers the SW and keeps the app shell offline', async (t) => {
  const executablePath = process.env.CHROMIUM_PATH || '/Applications/Brave Browser.app/Contents/MacOS/Brave Browser';
  if (!fs.existsSync(executablePath)) return t.skip('Set CHROMIUM_PATH to a local Chromium executable');
  const server = http.createServer((req, res) => {
    const pathname = new URL(req.url, 'http://127.0.0.1').pathname;
    const route = pathname.endsWith('/') ? pathname + 'index.html' : pathname;
    const file = path.resolve(dist, '.' + route);
    if (!file.startsWith(dist + path.sep)) { res.writeHead(403).end(); return; }
    fs.readFile(file, (error, bytes) => {
      if (error) { res.writeHead(404).end(); return; }
      const ext = path.extname(file);
      res.setHeader('Content-Type', ({ '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.webmanifest': 'application/manifest+json' })[ext] || 'application/octet-stream');
      res.end(bytes);
    });
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => server.close());
  const base = `http://127.0.0.1:${server.address().port}`;
  const browser = await chromium.launch({ executablePath, headless: true, args: ['--no-sandbox', '--disable-gpu'] });
  t.after(() => browser.close());
  const context = await browser.newContext({ viewport: { width: 1280, height: 900 } });
  const page = await context.newPage();
  await page.goto(`${base}/app/`, { waitUntil: 'load' });
  // Service worker registers and takes control.
  await page.waitForFunction(() => navigator.serviceWorker && navigator.serviceWorker.controller, null, { timeout: 10000 });
  const swState = await page.evaluate(async () => {
    const reg = await navigator.serviceWorker.getRegistration('/app/');
    return reg && reg.active ? reg.active.state : 'missing';
  });
  assert.equal(swState, 'activated');
  // Manifest is exposed to the browser.
  const manifestUrl = await page.evaluate(() => {
    const link = document.querySelector('link[rel="manifest"]');
    return link ? link.href : null;
  });
  assert.ok(manifestUrl && manifestUrl.endsWith('/app/manifest.webmanifest'));
  // Go offline: the already-opened shell must still load from cache.
  await context.setOffline(true);
  await page.reload({ waitUntil: 'load' });
  const title = await page.evaluate(() => document.title);
  assert.ok(title.includes('KidFocus'), `offline shell should still render, got title: ${title}`);
  await page.screenshot({ path: path.join(root, 'docs/r4/app-shell-offline.png'), fullPage: true });
});
