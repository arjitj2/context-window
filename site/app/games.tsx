import { GameClip } from "./game-clip";

/* The games, as docs/behavior.md ("The games") in the app repo describes them. Each shows its board as the
   panel draws it (public/games/): the quick games and pocket classics a short looping clip of the game
   playing itself, with its first frame as the poster (scripts/render-game-clips.sh), the puzzles a
   still (scripts/render-game-stills.sh). */

type Game = { name: string; line: string; image: string; alt: string };

const quick: Game[] = [
  {
    name: "Runner",
    line: "Jump the obstacles as they speed up. Hold Space for a longer, floatier hang.",
    image: "/games/runner.png",
    alt: "Runner: the player jumping the orange obstacles",
  },
  {
    name: "Stacker",
    line: "Drop sliding blocks onto a tower. Whatever hangs over gets trimmed off.",
    image: "/games/stacker.png",
    alt: "Stacker: blocks sliding in and dropping onto a growing tower",
  },
  {
    name: "Cave",
    line: "Hold Space to rise, let go to sink, through a tunnel that slowly narrows.",
    image: "/games/cave.png",
    alt: "Cave: the player rising and sinking through a winding tunnel",
  },
  {
    name: "Orbit",
    line: "A dot circles a ring and Space reverses it. Dodge the obstacles that appear on it.",
    image: "/games/orbit.png",
    alt: "Orbit: the dot reversing around its ring to dodge obstacles",
  },
  {
    name: "Meter",
    line: "Stop the sweeping needle inside the zone. Each hit makes the zone narrower.",
    image: "/games/meter.png",
    alt: "Meter: the needle stopped inside the zone, then a new, narrower zone",
  },
  {
    name: "Flip",
    line: "Run along the floor or the ceiling. Space flips gravity to miss what's coming.",
    image: "/games/flip.png",
    alt: "Flip: the player flipping between floor and ceiling past obstacles",
  },
];

/* The games in the spirit of the ones people play on their phones. */
const pocket: Game[] = [
  {
    name: "Flap",
    line: "Flap through the gaps. The ground and the pipes end the run; the top just stops you.",
    image: "/games/flap.png",
    alt: "Flap: the bird flapping through the gaps between pipes",
  },
  {
    name: "Railway Runners",
    line: "Weave between the trains, jump and roll, dodge the ones coming at you, and hop from roof to roof for coins.",
    image: "/games/railwayrunners.png",
    alt: "Railway Runners: the player running up a ramp and hopping across train roofs that fork left and right, collecting coins",
  },
  {
    name: "Little Feathers",
    line: "Hold Space to dive down the hills, let go to be thrown into the air, and stay ahead of nightfall.",
    image: "/games/littlefeathers.png",
    alt: "Little Feathers: a small bird thrown high off a hill, then diving down onto the next slope",
  },
  {
    name: "Spiral Drop",
    line: "Turn the tower to drop the ball through the gaps. Land on orange and it's over; fall three in a row to smash the next.",
    image: "/games/spiraldrop.png",
    alt: "Spiral Drop: a ball bouncing down a tower of rings with gaps and orange pieces, smashing through a level",
  },
  {
    name: "Scribble Hop",
    line: "Bounce up and pick your way at every fork. Some platforms vanish or burn away, and there are bugs to shoot and holes to go around.",
    image: "/games/scribblehop.png",
    alt: "Scribble Hop: the player bouncing up burning platforms, then taking one of two paths past a dark hole",
  },
  {
    name: "Jaywalk Avenue",
    line: "Hop across an endless street: dodge the cars, ride the logs, and clear the rails before the train.",
    image: "/games/jaywalkavenue.png",
    alt: "Jaywalk Avenue: the player hopping across roads, a river of drifting logs and train tracks, seen from above",
  },
];

const puzzles: (Game & { detail: string })[] = [
  {
    name: "Sudoku",
    detail: "easy · medium · hard",
    line: "Every puzzle has one solution, made on your Mac and graded by the techniques it needs. Stuck? Ask for a nudge toward the next step.",
    image: "/games/sudoku.png",
    alt: "Sudoku: a board partly filled in, with pencil marks in a few cells",
  },
  {
    name: "Minesweeper",
    detail: "easy · medium · hard",
    line: "No guessing: open the marked cell first, and the whole board can be cleared by logic alone.",
    image: "/games/minesweeper.png",
    alt: "Minesweeper: a board opened from its start, with two flags",
  },
  {
    name: "Chess puzzles",
    detail: "easy · medium · hard",
    line: "Find the winning line in a position from a real game. A wrong move just says try again.",
    image: "/games/chess.png",
    alt: "A chess puzzle with the white bishop picked up and its moves marked",
  },
  {
    name: "Merge",
    detail: "4×4",
    line: "Slide the tiles and equal ones merge, 2 into 4 into 8 and on up. One move per thought, and ⌘Z takes one back.",
    image: "/games/merge.png",
    alt: "Merge: a 4×4 board of numbered tiles, the biggest a 64",
  },
];

/** A puzzle's still: the board games are 560×500 at 2x. */
function Shot({ game, width, height }: { game: Game; width: number; height: number }) {
  return (
    // eslint-disable-next-line @next/next/no-img-element
    <img className="game-shot" src={game.image} alt={game.alt} width={width} height={height} loading="lazy" />
  );
}

/** Cards for games that show a looping clip. */
function Clips({ games }: { games: Game[] }) {
  return (
    <ul className="game-grid game-grid-clips">
      {games.map((g) => (
        <li key={g.name} className="game">
          <GameClip clip={g.image.replace(/\.png$/, ".mp4")} poster={g.image} label={g.alt} />
          <h4>{g.name}</h4>
          <p>{g.line}</p>
        </li>
      ))}
    </ul>
  );
}

export function Games() {
  return (
    <section className="section games" aria-labelledby="games-title">
      <header className="section-head">
        <h2 id="games-title">
          Sixteen small games, <em>one key away.</em>
        </h2>
        <div className="games-tab">
          <kbd className="tab-key">tab</kbd>
          <p>
            Tap Tab to switch games, or hold it to pick one from a list of all sixteen. A run you
            leave stays paused where it was, and your best score in each is kept.
          </p>
        </div>
      </header>

      <div className="game-group">
        <div className="game-group-head">
          <h3>Quick games</h3>
          <p>A key or two. A run lasts seconds.</p>
        </div>
        <Clips games={quick} />
      </div>

      <div className="game-group">
        <div className="game-group-head">
          <h3>Pocket classics</h3>
          <p>The kind you&rsquo;d play on your phone, minus the phone.</p>
        </div>
        <Clips games={pocket} />
      </div>

      <div className="game-group">
        <div className="game-group-head">
          <h3>Puzzles</h3>
          <p>They save your place, so the next wait picks up where you left off.</p>
        </div>
        <ul className="game-grid game-grid-puzzles">
          {puzzles.map((g) => (
            <li key={g.name} className="game game-long">
              <Shot game={g} width={560} height={500} />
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
