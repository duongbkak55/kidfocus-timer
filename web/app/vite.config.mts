import { defineConfig } from "vite";
import { fileURLToPath } from "node:url";
import { readFileSync } from "node:fs";

const gradleKts = readFileSync(
  fileURLToPath(new URL("../../app/build.gradle.kts", import.meta.url)),
  "utf8",
);
const appVersion =
  /versionName\s*=\s*"([^"]+)"/.exec(gradleKts)?.[1] ?? "unknown";

export default defineConfig({
  define: { __APP_VERSION__: JSON.stringify(appVersion) },
  root: fileURLToPath(new URL(".", import.meta.url)),
  base: "/app/",
  publicDir: "public",
  server: { fs: { allow: ["../.."] } },
  build: {
    outDir: "../dist/app",
    emptyOutDir: true,
    commonjsOptions: { include: [/node_modules/, /shared\/sync\/sync-v2\.js/] },
  },
});
