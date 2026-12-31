# Context Window site

The landing page and update feed for Context Window, at https://contextwindow.arjit.me.
A static Next.js export (`output: "export"`) deployed on Vercel from this folder.

## Run and build

```bash
npm install
npm run dev      # http://localhost:3000
npm run build    # static site in out/
```

## Where things live

- `app/page.tsx`: the landing page. `app/globals.css`: all styles.
- The panel recording slot is the `figure[data-media-slot="panel-recording"]` in
  `app/page.tsx` (marked with a comment). It shows the app icon until a GIF or video replaces it.
- `app/games.tsx`: the games catalog. `app/game-clip.tsx` plays a game's looping clip.
  `public/games/`: the quick games' and pocket classics' clips and posters (`scripts/render-game-clips.sh` in the
  repo root) and the puzzles' stills (`scripts/render-game-stills.sh`).
- `public/logo-*.png`, `public/favicon.*`: copied from `../Resources/brand/` by
  `scripts/copy-brand.mjs` before `dev`, `build` and `generate:og`. Not committed here.
- `public/og.png`: the link preview, made by `npm run generate:og` (headless Chrome, and ffmpeg
  for the panel frame from `public/demo.mp4`).
- `public/appcast.xml`: the Sparkle update feed, served with `Cache-Control: no-cache`.
  `scripts/release.sh` in the repo root adds an item to it for each release.

## Downloads

DMGs are GitHub Release assets on `arjitj2/context-window`, not files on the site. The
Download buttons and `/download` (a redirect in `vercel.json`) point at
`https://github.com/arjitj2/context-window/releases/latest/download/ContextWindow.dmg`,
which always resolves to the newest release.

## Deploys

Vercel builds this folder (Root Directory `site`) on pushes to `main`. `ignoreCommand` in
`vercel.json` skips the build when a commit changes nothing in `site/` or
`Resources/brand/`.
