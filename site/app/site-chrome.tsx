import Link from "next/link";

/* The corner-window mark, drawn inline so it stays crisp at any size. */
export function Mark({ size = 28, title }: { size?: number; title?: string }) {
  return (
    <svg
      className="mark"
      width={size}
      height={size}
      viewBox="64 64 896 896"
      role={title ? "img" : undefined}
      aria-hidden={title ? undefined : true}
      aria-label={title}
    >
      <rect x="64" y="64" width="896" height="896" rx="200" fill="#FBF9F4" stroke="#2B2A27" strokeOpacity="0.14" strokeWidth="16" />
      <rect x="224" y="288" width="576" height="448" rx="64" fill="none" stroke="#2B2A27" strokeWidth="64" />
      <rect x="448" y="448" width="256" height="192" rx="32" fill="#E8743B" />
    </svg>
  );
}

/* The newest release's DMG on GitHub. The stable asset name always resolves
   to the latest release; /download redirects here too (vercel.json). */
export const DOWNLOAD_URL =
  "https://github.com/arjitj2/context-window/releases/latest/download/ContextWindow.dmg";

/* The source code. */
export const SOURCE_URL = "https://github.com/arjitj2/context-window";

/* GitHub's mark (the Octocat silhouette). */
function GitHubMark({ className }: { className?: string }) {
  return (
    <svg className={className} viewBox="0 0 16 16" aria-hidden="true">
      <path
        fill="currentColor"
        d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.013 8.013 0 0016 8c0-4.42-3.58-8-8-8z"
      />
    </svg>
  );
}

/* The secondary button next to Download: the code is open. */
export function SourceButton() {
  return (
    <a className="source" href={SOURCE_URL}>
      <GitHubMark className="github" />
      <span>View source</span>
    </a>
  );
}

export function DownloadButton({ compact = false }: { compact?: boolean }) {
  return (
    <a className={compact ? "download download-compact" : "download"} href={DOWNLOAD_URL}>
      <svg className="apple" viewBox="0 0 17 20" aria-hidden="true">
        <path
          fill="currentColor"
          d="M14.06 10.62c-.02-2.12 1.73-3.14 1.81-3.19-.99-1.44-2.52-1.64-3.06-1.66-1.3-.13-2.54.77-3.2.77-.66 0-1.68-.75-2.76-.73-1.42.02-2.73.83-3.46 2.1-1.48 2.56-.38 6.35 1.06 8.43.7 1.02 1.54 2.16 2.64 2.12 1.06-.04 1.46-.69 2.74-.69 1.28 0 1.64.69 2.76.66 1.14-.02 1.86-1.04 2.56-2.06.81-1.18 1.14-2.32 1.16-2.38-.03-.01-2.22-.85-2.25-3.37zM11.95 4.4c.58-.71.98-1.69.87-2.67-.84.03-1.86.56-2.46 1.27-.54.62-1.01 1.62-.88 2.58.93.07 1.89-.48 2.47-1.18z"
        />
      </svg>
      <span>{compact ? "Download" : "Download for Mac"}</span>
    </a>
  );
}

export function TopBar() {
  return (
    <header className="topbar">
      <Link className="brand" href="/" aria-label="Context Window home">
        <Mark size={26} />
        <span>Context Window</span>
      </Link>
      <nav className="topbar-links" aria-label="Links">
        <a className="topbar-link" href={SOURCE_URL}>
          <GitHubMark className="github" />
          <span>GitHub</span>
        </a>
        <DownloadButton compact />
      </nav>
    </header>
  );
}

export function Footer() {
  return (
    <footer className="footer">
      <div className="footer-brand">
        <Mark size={22} />
        <span>Context Window</span>
      </div>
      <p>
        A free, open-source menu bar app for macOS 14 or later. <a href={SOURCE_URL}>Source on GitHub</a>
      </p>
      <p>
        Made by <a href="https://arjit.me">Arjit</a> · © 2026
      </p>
    </footer>
  );
}
