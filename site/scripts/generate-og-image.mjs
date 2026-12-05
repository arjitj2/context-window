// Renders public/og-image.png (1200×630) with headless Chrome.
// Run: npm run generate:og
import { spawn } from "node:child_process";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";

const root = process.cwd();
const outPath = path.join(root, "public", "og-image.png");
const chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const logo = (await readFile(path.join(root, "public", "logo-512.png"))).toString("base64");

const html = String.raw`<!doctype html>
<html><head><meta charset="utf-8" />
<link href="https://fonts.googleapis.com/css2?family=Newsreader:ital,opsz,wght@0,6..72,400;1,6..72,400&family=Martian+Mono:wght@400&display=block" rel="stylesheet" />
<style>
  html, body { margin: 0; width: 1200px; height: 630px; background: #F4F1EA; }
  .screen {
    position: absolute; inset: 36px; border: 8px solid #2B2A27; border-radius: 44px;
    background: radial-gradient(circle at 1px 1px, rgba(43,42,39,.12) 1px, transparent 1.4px) 0 0 / 22px 22px,
                linear-gradient(180deg, #FBF9F4, #F4F1EA);
  }
  .copy { position: absolute; left: 64px; top: 62px; width: 640px; }
  .eyebrow { font: 400 15px "Martian Mono", monospace; letter-spacing: .08em; text-transform: uppercase; color: #57544d; }
  h1 { margin: 26px 0 0; font: 400 82px/0.98 "Newsreader", serif; letter-spacing: -0.025em; color: #2B2A27; }
  h1 em { display: block; color: #C95C27; }
  .note { margin-top: 30px; font: 400 16px "Martian Mono", monospace; color: #8a857a; }
  .corner {
    position: absolute; right: 30px; bottom: 30px; width: 330px; height: 250px; border-radius: 22px;
    background: #E8743B; display: grid; place-items: center;
    box-shadow: 0 24px 50px -24px rgba(201,92,39,.75);
  }
  .corner img { width: 190px; height: 190px; filter: drop-shadow(0 14px 18px rgba(80,30,8,.28)); }
</style></head>
<body>
  <div class="screen">
    <div class="copy">
      <div class="eyebrow">Context Window</div>
      <h1>Stay in context <em>while your agent works.</em></h1>
      <div class="note">A free menu bar app for Mac</div>
    </div>
    <div class="corner"><img src="data:image/png;base64,${logo}" /></div>
  </div>
</body></html>`;

const dir = await mkdtemp(path.join(tmpdir(), "cw-og-"));
const htmlPath = path.join(dir, "og.html");
await writeFile(htmlPath, html);

await new Promise((resolve, reject) => {
  const p = spawn(chrome, [
    "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
    "--virtual-time-budget=5000", "--window-size=1200,630", `--screenshot=${outPath}`, `file://${htmlPath}`,
  ], { stdio: "inherit" });
  p.on("exit", (code) => (code === 0 ? resolve() : reject(new Error(`chrome exited ${code}`))));
});
await rm(dir, { recursive: true, force: true });
console.log(`Wrote ${outPath}`);
