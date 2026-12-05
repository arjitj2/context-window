import type { ReactNode } from "react";

/* The games, as docs/behavior.md ("The games") in the app repo describes them.
   Each has a small line drawing in the site's ink and orange. */

const INK = "#2B2A27";
const ORANGE = "#E8743B";
const RULE = "#D9D3C5";

function Art({ children }: { children: ReactNode }) {
  return (
    <svg className="game-art" viewBox="0 0 120 72" aria-hidden="true">
      {children}
    </svg>
  );
}

const quick: { name: string; line: string; art: ReactNode }[] = [
  {
    name: "Runner",
    line: "Jump the obstacles as they speed up. Hold Space for a longer, floatier hang.",
    art: (
      <Art>
        <line x1="10" y1="56" x2="110" y2="56" stroke={INK} strokeWidth="2" />
        <path d="M30 54 Q 48 14 66 54" fill="none" stroke={RULE} strokeWidth="2" strokeDasharray="3 4" />
        <rect x="42" y="22" width="11" height="11" rx="2" fill={INK} />
        <rect x="62" y="42" width="7" height="14" rx="1" fill={ORANGE} />
        <rect x="94" y="46" width="7" height="10" rx="1" fill={ORANGE} />
      </Art>
    ),
  },
  {
    name: "Stacker",
    line: "Drop sliding blocks onto a tower. Whatever hangs over gets trimmed off.",
    art: (
      <Art>
        <line x1="20" y1="62" x2="100" y2="62" stroke={INK} strokeWidth="2" />
        <rect x="38" y="50" width="44" height="11" rx="2" fill={INK} />
        <rect x="41" y="38" width="38" height="11" rx="2" fill={INK} />
        <rect x="44" y="26" width="32" height="11" rx="2" fill={INK} />
        <rect x="56" y="10" width="32" height="11" rx="2" fill={ORANGE} />
        <path d="M94 15.5h10m-3-3 3 3-3 3M50 15.5H40m3-3-3 3 3 3" fill="none" stroke={RULE} strokeWidth="2" />
      </Art>
    ),
  },
  {
    name: "Flap",
    line: "Flap through the gaps. The ground and the pipes end the run; the top just stops you.",
    art: (
      <Art>
        <rect x="58" y="4" width="16" height="22" rx="2" fill={INK} />
        <rect x="58" y="48" width="16" height="20" rx="2" fill={INK} />
        <rect x="96" y="4" width="16" height="30" rx="2" fill={INK} />
        <rect x="96" y="56" width="16" height="12" rx="2" fill={INK} />
        <path d="M14 48 Q 26 30 38 38" fill="none" stroke={RULE} strokeWidth="2" strokeDasharray="3 4" />
        <circle cx="42" cy="36" r="6" fill={ORANGE} />
      </Art>
    ),
  },
  {
    name: "Cave",
    line: "Hold Space to rise, let go to sink, through a tunnel that slowly narrows.",
    art: (
      <Art>
        <path d="M0 4 H120 V14 C100 14 92 26 72 26 S40 10 20 18 S6 22 0 22 Z" fill="#B9B2A3" />
        <path d="M0 68 H120 V50 C100 50 92 62 72 62 S40 44 20 52 S6 54 0 54 Z" fill="#B9B2A3" />
        <path d="M0 22 S 6 22 20 18 S 52 26 72 26 S 100 14 120 14" fill="none" stroke={INK} strokeWidth="2" />
        <path d="M0 54 S 6 54 20 52 S 52 62 72 62 S 100 50 120 50" fill="none" stroke={INK} strokeWidth="2" />
        <path d="M18 38 C 34 30 46 34 58 42" fill="none" stroke={RULE} strokeWidth="2" strokeDasharray="3 4" />
        <circle cx="62" cy="43" r="5" fill={ORANGE} />
      </Art>
    ),
  },
  {
    name: "Orbit",
    line: "A dot circles a ring and Space reverses it. Dodge the obstacles that appear on it.",
    art: (
      <Art>
        <circle cx="60" cy="36" r="24" fill="none" stroke={INK} strokeWidth="2" />
        <circle cx="60" cy="12" r="5" fill={ORANGE} />
        <rect x="79" y="45" width="9" height="9" rx="2" fill={INK} transform="rotate(30 83.5 49.5)" />
        <rect x="32" y="45" width="9" height="9" rx="2" fill={RULE} transform="rotate(-30 36.5 49.5)" />
        <path d="M72 9 a 30 30 0 0 1 12 8" fill="none" stroke={RULE} strokeWidth="2" />
      </Art>
    ),
  },
  {
    name: "Meter",
    line: "Stop the sweeping needle inside the zone. Each hit makes the zone narrower.",
    art: (
      <Art>
        <path d="M24 60 A 36 36 0 0 1 96 60" fill="none" stroke={INK} strokeWidth="2" />
        <path d="M76.9 31.2 A 36 36 0 0 1 88.2 44" fill="none" stroke={ORANGE} strokeWidth="9" />
        <line x1="60" y1="60" x2="84" y2="38" stroke={INK} strokeWidth="2.5" strokeLinecap="round" />
        <circle cx="60" cy="60" r="4" fill={INK} />
      </Art>
    ),
  },
  {
    name: "Flip",
    line: "Run along the floor or the ceiling. Space flips gravity to miss what's coming.",
    art: (
      <Art>
        <line x1="10" y1="10" x2="110" y2="10" stroke={INK} strokeWidth="2" />
        <line x1="10" y1="62" x2="110" y2="62" stroke={INK} strokeWidth="2" />
        <rect x="26" y="11" width="11" height="11" rx="2" fill={INK} />
        <path d="M31.5 28 V 50 m-3 -3 3 3 3 -3" fill="none" stroke={RULE} strokeWidth="2" />
        <rect x="58" y="11" width="8" height="14" rx="1" fill={ORANGE} />
        <rect x="88" y="47" width="8" height="15" rx="1" fill={ORANGE} />
      </Art>
    ),
  },
];

const longer: { name: string; detail: string; line: string; art: ReactNode }[] = [
  {
    name: "Sudoku",
    detail: "easy · medium · hard",
    line: "Every puzzle has one solution, made on your Mac and graded by the techniques it needs. Stuck? Ask for a nudge toward the next step.",
    art: (
      <Art>
        <rect x="33" y="9" width="54" height="54" rx="3" fill="#FBF9F4" stroke={INK} strokeWidth="2" />
        <path d="M51 9v54M69 9v54M33 27h54M33 45h54" stroke={RULE} strokeWidth="1.5" />
        <rect x="52" y="28" width="16" height="16" fill={ORANGE} fillOpacity="0.18" stroke={ORANGE} strokeWidth="1.5" />
        <g fontFamily="ui-monospace, monospace" fontSize="11" fill={INK} textAnchor="middle">
          <text x="42" y="22">5</text>
          <text x="78" y="22">3</text>
          <text x="42" y="40">8</text>
          <text x="60" y="58">1</text>
          <text x="78" y="58">9</text>
        </g>
        <text x="60" y="40" fontFamily="ui-monospace, monospace" fontSize="11" fill={ORANGE} textAnchor="middle">7</text>
      </Art>
    ),
  },
  {
    name: "Minesweeper",
    detail: "easy · medium · hard",
    line: "No guessing: open the marked cell first, and the whole board can be cleared by logic alone.",
    art: (
      <Art>
        {[0, 1, 2, 3, 4].map((c) =>
          [0, 1, 2].map((r) => {
            const open = (r === 2 && c < 3) || (r === 1 && c < 2);
            return (
              <rect
                key={`${c}-${r}`}
                x={22 + c * 16}
                y={12 + r * 16}
                width="15"
                height="15"
                rx="2"
                fill={open ? "#ECE7DC" : "#FBF9F4"}
                stroke={open ? "none" : RULE}
              />
            );
          }),
        )}
        <g fontFamily="ui-monospace, monospace" fontSize="10" textAnchor="middle" fontWeight="700">
          <text x="29.5" y="39.5" fill="#4A6FA5">1</text>
          <text x="45.5" y="39.5" fill="#4F7A45">2</text>
          <text x="61.5" y="55.5" fill="#4A6FA5">1</text>
        </g>
        <path d="M80 18 v12 M80 18 l8 3 -8 3" fill={ORANGE} stroke={ORANGE} strokeWidth="1.5" strokeLinejoin="round" />
        <circle cx="61.5" cy="35.5" r="5.5" fill="none" stroke={ORANGE} strokeWidth="1.5" />
      </Art>
    ),
  },
  {
    name: "Chess puzzles",
    detail: "easy · medium · hard",
    line: "Find the winning line in a position from a real game. A wrong move just says try again.",
    art: (
      <Art>
        {[0, 1, 2, 3].map((c) =>
          [0, 1, 2].map((r) => (
            <rect
              key={`${c}-${r}`}
              x={28 + c * 16}
              y={12 + r * 16}
              width="16"
              height="16"
              fill={(c + r) % 2 === 0 ? "#ECE7DC" : "#B9B2A3"}
            />
          )),
        )}
        <rect x="28" y="12" width="64" height="48" fill="none" stroke={INK} strokeWidth="2" />
        <text x="52" y="40" fontSize="15" textAnchor="middle" fill={INK} fontFamily="'Apple Symbols', 'Segoe UI Symbol', serif">♞</text>
        <text x="84" y="24" fontSize="15" textAnchor="middle" fill={INK} fontFamily="'Apple Symbols', 'Segoe UI Symbol', serif">♚</text>
        <circle cx="68" cy="52" r="3" fill={ORANGE} />
        <circle cx="84" cy="36" r="3" fill={ORANGE} />
      </Art>
    ),
  },
];

export function Games() {
  return (
    <section className="section games" aria-labelledby="games-title">
      <header className="section-head">
        <h2 id="games-title">
          Ten small games, <em>one key away.</em>
        </h2>
      </header>

      <div className="game-group">
        <div className="game-group-head">
          <h3>Quick games</h3>
          <p>One key. A run lasts seconds.</p>
        </div>
        <ul className="game-grid game-grid-quick">
          {quick.map((g) => (
            <li key={g.name} className="game">
              {g.art}
              <h4>{g.name}</h4>
              <p>{g.line}</p>
            </li>
          ))}
          <li className="game game-tab">
            <kbd className="tab-key">tab</kbd>
            <p>
              Tab switches games. A run you leave stays paused where it was, and your best score
              in each is kept.
            </p>
          </li>
        </ul>
      </div>

      <div className="game-group">
        <div className="game-group-head">
          <h3>Longer games</h3>
          <p>They save your place, so the next wait picks up where you left off.</p>
        </div>
        <ul className="game-grid game-grid-longer">
          {longer.map((g) => (
            <li key={g.name} className="game game-long">
              {g.art}
              <h4>
                {g.name} <span className="game-detail">{g.detail}</span>
              </h4>
              <p>{g.line}</p>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}
