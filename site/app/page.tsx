import { Games } from "./games";
import { releaseNote } from "./release";
import { DownloadButton, Footer, Mark, SourceButton, TopBar } from "./site-chrome";

export default function Home() {
  return (
    <>
      <TopBar />
      <main>
        <Hero />
        <HowItWorks />
        <Glance />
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
            Your agent takes two minutes. Your &ldquo;quick check&rdquo; of X and Slack takes twenty.
            Context Window keeps you in context while your agent does its work.
          </p>
          <div className="cta">
            <div className="cta-buttons">
              <DownloadButton />
              <SourceButton />
            </div>
            <p className="cta-note">{releaseNote}</p>
          </div>
        </div>

        {/* The panel recording, made by scripts/record-demo.sh (made-up threads). */}
        <figure className="corner" data-media-slot="panel-recording">
          <div className="corner-media">
            <video
              autoPlay
              loop
              muted
              playsInline
              poster="/demo-poster.png"
              width={752}
              height={564}
              aria-label="The Context Window panel: Runner playing above a list of agent threads, one of which finishes"
            >
              <source src="/demo.mp4" type="video/mp4" />
            </video>
          </div>
        </figure>
      </div>
      <WorksWith />
    </section>
  );
}

/* The apps Context Window follows, local and cloud conversations in each. */
const apps = [
  { name: "Claude Desktop", icon: "/apps/claude.png" },
  { name: "Codex Desktop", icon: "/apps/codex.png" },
  { name: "Antigravity", icon: "/apps/antigravity.png" },
];

function WorksWith() {
  return (
    <div className="works-with">
      <p className="works-with-label" id="works-with-label">
        Works with
        <span className="works-with-note">Local and cloud conversations</span>
      </p>
      <ul className="works-with-apps" aria-labelledby="works-with-label">
        {apps.map((app) => (
          <li key={app.name} className="works-app">
            {/* eslint-disable-next-line @next/next/no-img-element -- a 56 px icon, served as is */}
            <img src={app.icon} alt="" width={56} height={56} />
            <span className="works-app-name">{app.name}</span>
          </li>
        ))}
      </ul>
    </div>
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
            You send a prompt in Claude, Codex or Antigravity and the agent gets going. Context Window waits until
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

/* Glance mode: in any other app, the panel shows the status list alone. Drawn in HTML
   (made-up threads), in the panel's own colors. */
function Glance() {
  return (
    <section className="section glance" aria-labelledby="glance-title">
      <header className="section-head">
        <h2 id="glance-title">
          Somewhere else? <em>A glance at your threads.</em>
        </h2>
      </header>

      <div className="glance-body">
        <div className="glance-copy">
          <p>
            Switch to your browser, Slack or your editor while agents work, and
            the game stays away. A small panel shows your threads instead:
            what&rsquo;s working, what&rsquo;s done, what needs you, and how
            long your agents have been waiting on you.
          </p>
          <p>
            It never takes a key you&rsquo;re using. Click a row to jump back to
            that conversation, or press <kbd>⌃⌥Space</kbd> then <kbd>↩</kbd>.
            Start typing and it gets out of the way.
          </p>
        </div>

        <div className="glance-frame">
          <figure
            className="glance-panel"
            aria-label="Glance mode: the status list alone, three agent threads with their times"
          >
            <p className="gp-banner">
              <strong>Waiting on you for 3:20</strong> · 2 ready
            </p>
            <ul className="gp-rows">
              <li className="gp-row">
                <span className="gp-sel">▸</span>
                <span className="gp-mark gp-needs">!</span>
                <span className="gp-title">Fix flaky checkout test</span>
                <span className="gp-time gp-needs">needs you 0:45</span>
                <span className="gp-go">↩</span>
              </li>
              <li className="gp-row">
                <span className="gp-sel" />
                <span className="gp-mark gp-done">✓</span>
                <span className="gp-title">Write migration for invoices</span>
                <span className="gp-time gp-done">done 3:20</span>
                <span className="gp-go" />
              </li>
              <li className="gp-row">
                <span className="gp-sel" />
                <span className="gp-mark gp-working">●</span>
                <span className="gp-title">Refactor auth middleware</span>
                <span className="gp-time">working 6:12</span>
                <span className="gp-go" />
              </li>
            </ul>
            <p className="gp-keys">
              <b>⌃⌥Space</b> focus · or click a row
            </p>
          </figure>
        </div>
      </div>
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
          Reads Claude&rsquo;s, Codex&rsquo;s and Antigravity&rsquo;s logs and local files on your Mac,
          to know when an agent is working, done or needs you.
        </li>
        <li>
          With cloud threads on, reads the window structure of Claude, Codex and Antigravity
          (through Accessibility) to see which conversation you&rsquo;re on. Never screenshots or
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
      <div className="cta-buttons">
        <DownloadButton />
        <SourceButton />
      </div>
      <p className="cta-note">{releaseNote}</p>
    </section>
  );
}
