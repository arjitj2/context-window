// Renders public/og.png (1200×630), the link preview, with headless Chrome. It says outright what
// Context Window is: the headline, a one-line tagline, and the panel mid-game (a frame of
// public/demo.mp4, taken with ffmpeg). Run: npm run generate:og
import { spawn } from "node:child_process";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";

const root = process.cwd();
const outPath = path.join(root, "public", "og.png");
const chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const dir = await mkdtemp(path.join(tmpdir(), "cw-og-"));

// Runner mid-jump, with the status list under it.
const framePath = path.join(dir, "panel.png");
await run("ffmpeg", ["-v", "error", "-y", "-ss", "3.5", "-i", path.join(root, "public", "demo.mp4"), "-frames:v", "1", framePath]);
const panel = (await readFile(framePath)).toString("base64");

const html = String.raw`<!doctype html>
<html><head><meta charset="utf-8" />
<link href="https://fonts.googleapis.com/css2?family=Newsreader:ital,opsz,wght@0,6..72,400;1,6..72,400&family=Martian+Mono:wght@400&family=Hanken+Grotesk:wght@400;600&display=block" rel="stylesheet" />
<style>
  html, body { margin: 0; width: 1200px; height: 630px; background: #F4F1EA; }
  .screen {
    position: absolute; inset: 36px; border: 8px solid #2B2A27; border-radius: 40px;
    background: radial-gradient(circle at 1px 1px, rgba(43,42,39,.11) 1px, transparent 1.4px) 0 0 / 22px 22px,
                linear-gradient(180deg, #FBF9F4, #F4F1EA);
    display: grid; grid-template-columns: 1fr 440px; align-items: center; gap: 36px; padding: 0 44px 0 64px;
  }
  .eyebrow { margin: 0 0 14px; font: 400 15px "Martian Mono", monospace; letter-spacing: .12em; color: #57544d; }
  h1 { margin: 0; font: 400 68px/1.04 "Newsreader", serif; letter-spacing: -0.015em; color: #2B2A27; }
  h1 em { display: block; color: #C95C27; }
  .tagline { margin: 26px 0 0; font: 400 29px/1.34 "Hanken Grotesk", sans-serif; color: #57544d; }
  .tagline strong { font-weight: 600; color: #2B2A27; }
  .corner {
    padding: 14px; border-radius: 22px; background: #E8743B;
    box-shadow: 0 1px 0 rgba(255,255,255,.25) inset, 0 24px 50px -24px rgba(201,92,39,.75);
  }
  .corner img { display: block; width: 100%; border-radius: 12px; }
</style></head>
<body>
  <div class="screen">
    <div>
      <p class="eyebrow">CONTEXT WINDOW · FREE FOR MAC</p>
      <h1>Stay in context <em>while your agent works.</em></h1>
      <p class="tagline"><strong>A tiny keyboard game</strong> while Claude, Codex or Antigravity works. One key takes you back.</p>
    </div>
    <div class="corner"><img src="data:image/png;base64,${panel}" /></div>
  </div>
</body></html>`;

const htmlPath = path.join(dir, "og.html");
await writeFile(htmlPath, html);

await run(chrome, [
  "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
  "--virtual-time-budget=5000", "--window-size=1200,630", `--screenshot=${outPath}`, `file://${htmlPath}`,
]);
await rm(dir, { recursive: true, force: true });
console.log(`Wrote ${outPath}`);

function run(command, args) {
  return new Promise((resolve, reject) => {
    const p = spawn(command, args, { stdio: "inherit" });
    p.on("exit", (code) => (code === 0 ? resolve() : reject(new Error(`${command} exited ${code}`))));
  });
}
