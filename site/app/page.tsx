import { Games } from "./games";
import { DownloadButton, Footer, Mark, TopBar } from "./site-chrome";

export default function Home() {
  return (
    <>
      <TopBar />
      <main>
        <Hero />
        <WorksWith />
        <HowItWorks />
        <Games />
        <Privacy />
        <Closing />
      </main>
      <Footer />
    </>
  );
}

/* The hero is drawn as the logo: a window outline with the panel filling its
   bottom-right corner. The orange corner holds the panel recording. */
function Hero() {
  return (
    <section className="hero" aria-labelledby="hero-title">
      <div className="screen">
        <div className="screen-copy">
          <h1 id="hero-title">
            Stay in context <em>while your agent works.</em>
          </h1>
          <p className="lede">
            Do you find yourself scrolling X, Reddit, Hacker News or Instagram while your agent
            works, and lose track of time? Context Window keeps you in context while your agent
            does its work.
          </p>
          <div className="cta">
            <DownloadButton />
            <p className="cta-note">Coming Monday, December 7 · macOS 14 or later · free</p>
          </div>
        </div>

        {/* ───────────────────────────────────────────────────────────────
            PANEL RECORDING GOES HERE.
            Replace the <img> below with the GIF / video of the panel, e.g.
              <video src="/panel.mp4" autoPlay muted loop playsInline />
            or <img src="/panel.gif" alt="…" />. The slot is the orange
            corner of the window; it scales the media to fit (object-fit:
            contain), so any aspect around 4:3 works. Until then it shows
            the app icon.
            ─────────────────────────────────────────────────────────────── */}
        <figure className="corner" data-media-slot="panel-recording">
          <div className="corner-media">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src="/logo-512.png" alt="The Context Window app icon" width={512} height={512} />
          </div>
          <figcaption>The panel, in its corner</figcaption>
        </figure>
      </div>
    </section>
  );
}

function HowItWorks() {
  return (
    <section className="section how" aria-labelledby="how-title">
      <header className="section-head">
        <h2 id="how-title">
          A small place to wait, <em>right where you were.</em>
        </h2>
      </header>

      <ol className="steps">
        <li className="step">
          <div className="step-art" aria-hidden="true">
            <div className="thread">
              <span className="thread-dot" />
              <span className="thread-title">Refactor the parser</span>
              <span className="thread-time">working</span>
            </div>
          </div>
          <p className="step-n">01</p>
          <h3>Your agent starts working.</h3>
          <p>
            You send a prompt in Claude or Codex and the agent gets going. Context Window waits until
            you&rsquo;ve stopped typing.
          </p>
        </li>

        <li className="step">
          <div className="step-art" aria-hidden="true">
            <div className="mini-screen">
              <div className="mini-panel">
                <div className="runner">
                  <span className="runner-floor" />
                  <span className="runner-hero" />
                  <span className="runner-block" />
                </div>
              </div>
            </div>
          </div>
          <p className="step-n">02</p>
          <h3>A tiny game slides into the corner.</h3>
          <p>
            A keyboard game, small enough to put down at any moment, appears in the corner of your
            screen. Space to play. No feeds, no notifications.
          </p>
        </li>

        <li className="step">
          <div className="step-art" aria-hidden="true">
            <div className="keys">
              <kbd className="key key-wide">↩</kbd>
              <span className="keys-label">
                <span className="done">✓</span> done 0:04
              </span>
            </div>
          </div>
          <p className="step-n">03</p>
          <h3>One key takes you back.</h3>
          <p>
            When the agent is ready for you, press Enter and you&rsquo;re straight back in that
            conversation, still in context.
          </p>
        </li>
      </ol>
    </section>
  );
}

/* One compact line under the hero: which apps, and the one setup note. */
function WorksWith() {
  return (
    <section className="works" aria-label="Works with">
      <p className="works-line">
        Works with <strong>Claude Desktop</strong> and <strong>Codex Desktop</strong>: local and
        cloud threads.
      </p>
      <p className="works-note">
        Cloud threads are optional and use the macOS Accessibility permission.
      </p>
    </section>
  );
}

function Privacy() {
  return (
    <section className="section privacy" aria-labelledby="privacy-title">
      <header className="section-head">
        <h2 id="privacy-title">
          It stays <em>on your Mac.</em>
        </h2>
      </header>

      <ul className="privacy-list">
        <li>
          Reads Claude&rsquo;s and Codex&rsquo;s logs on your Mac, to know when an agent is
          working, done or needs you.
        </li>
        <li>
          With cloud threads on, reads the window structure of Claude and Codex (through
          Accessibility) to see which conversation you&rsquo;re on. Never screenshots or
          recordings.
        </li>
        <li>Never sends your prompts, code or conversations anywhere.</li>
        <li>
          The only network requests are a daily update check to <code>contextwindow.arjit.me</code>,
          and, when you choose to install an update, its download from <code>github.com</code>.
        </li>
        <li>
          Everything it stores stays in <code>~/Library/Application Support/ContextWindow</code>.
        </li>
      </ul>
    </section>
  );
}

function Closing() {
  return (
    <section className="closing" aria-label="Download">
      <Mark size={56} />
      <p className="closing-line">
        Next time your agent is thinking, <em>stay with it.</em>
      </p>
      <DownloadButton />
      <p className="cta-note">Coming Monday, December 7 · macOS 14 or later · free</p>
    </section>
  );
}
