import Link from "next/link";
import { ArticleShell, A, H2, P, SECTION } from "@/components/ArticleShell";
import { BadgeIcon } from "@/components/BadgeIcon";
import { Board } from "@/components/Board";
import { DEMO } from "@/lib/demo-game";
import { BADGE } from "@/lib/review";
import { pageMeta } from "@/lib/site";

const PATH = "/blunder-mistake-inaccuracy";
const TITLE = "Inaccuracy vs mistake vs blunder in chess";
const META_TITLE = "Inaccuracy vs Mistake vs Blunder in Chess";
const DESCRIPTION =
  "An inaccuracy loses 5-10% of your winning chances, a mistake 10-28%, and a blunder 28% or more. See the exact rules, special cases, and real examples.";

export const metadata = pageMeta(PATH, META_TITLE, DESCRIPTION);

const TH = "border-b border-line px-4 py-3 text-left font-bold";
const TD = "border-b border-line px-4 py-3";

const LEVELS = [
  ["Inaccuracy", "?!", "5% to under 10%", "A small slip. You are still fine, but you gave something up."],
  ["Mistake", "?", "10% to under 28%", "A real error your opponent can use."],
  ["Blunder", "??", "28% or more", "Throws the game away, or walks into mate."],
] as const;

// "9... b5" / "10. Nxb5", as the homepage writes moves.
const num = (m: { ply: number; color: string; san: string }) => `${Math.ceil(m.ply / 2)}.${m.color === "black" ? ".." : ""} ${m.san}`;

const byPly = (ply: number) => {
  const m = DEMO.moves.find((x) => x.ply === ply);
  if (!m) throw new Error(`demo ply ${ply} missing`);
  return m;
};

export default function BlunderMistakeInaccuracy() {
  const inaccuracy = byPly(8);
  const mistake = byPly(18);
  const inaccuracy2 = byPly(24);

  return (
    <ArticleShell path={PATH} title={TITLE} description={DESCRIPTION} modified="2026-12-11" updated="December 2026">
      <section className={SECTION}>
        <h2 className={H2}>What is the difference between an inaccuracy, a mistake, and a blunder?</h2>
        <p className={P}>
          The difference is how much of your winning chances a move gives away. In Hindsight, an inaccuracy loses 5% to under 10%, a mistake loses 10% to under
          28%, and a blunder loses 28% or more. Smaller losses are not flagged as errors: under 3% is Excellent and 3% to 5% is Good.
        </p>
        <p className={P}>
          Hindsight Chess reviews your Chess.com and Lichess games with{" "}
          <a href="https://stockfishchess.org/" className={A}>
            Stockfish 19
          </a>{" "}
          in your browser. It is not Chess.com and is not affiliated with it. It uses the same ten labels as Chess.com Game Review, with its own open thresholds
          calibrated to match.
        </p>
        <div className="mt-6 max-w-[72ch] overflow-x-auto">
          <table className="w-full text-left text-base">
            <caption className="pb-3 text-left text-sm text-muted">The three error labels in Hindsight</caption>
            <thead>
              <tr>
                <th scope="col" className={TH}>
                  Label
                </th>
                <th scope="col" className={TH}>
                  Symbol
                </th>
                <th scope="col" className={TH}>
                  Win% lost
                </th>
                <th scope="col" className={TH}>
                  What it means
                </th>
              </tr>
            </thead>
            <tbody>
              {LEVELS.map(([label, symbol, lost, note]) => (
                <tr key={label}>
                  <th scope="row" className={`${TD} font-bold text-fg`}>
                    <span className="flex items-center gap-2">
                      <BadgeIcon badge={label.toLowerCase() as "inaccuracy" | "mistake" | "blunder"} size={22} />
                      {label}
                    </span>
                  </th>
                  <td className={`${TD} font-mono`}>{symbol}</td>
                  <td className={`${TD} font-mono`}>{lost}</td>
                  <td className={TD}>{note}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <p className={P}>
          &ldquo;Win% lost&rdquo; is your winning chances before the move minus your winning chances after it. For the other seven labels, see{" "}
          <Link href="/chess-move-classifications" className={A}>
            all chess move classifications
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Why winning chances instead of raw centipawns?</h2>
        <p className={P}>
          Because the same centipawn loss does not mean the same thing everywhere. Dropping a pawn in an equal position can decide the game, while dropping a pawn
          when you are up a queen barely matters. Converting the engine&rsquo;s centipawn score into winning chances captures that, so one 10% mistake means roughly
          the same thing in any position. The conversion formula is explained on{" "}
          <Link href="/how-it-works" className={A}>
            how it works
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Special blunders: walking into mate and throwing away a win</h2>
        <p className={P}>Two cases are marked as blunders even without a big win% drop on paper:</p>
        <ul className="mt-4 max-w-[60ch] list-disc space-y-2 pl-6 text-lg text-muted">
          <li>
            Walking into a forced mate that a human could see, when you were not already losing badly (at least 15% winning chances before the move).
          </li>
          <li>Stalemating, or otherwise forcing a draw, from a winning position (75% or more).</li>
        </ul>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>The rule in losing positions</h2>
        <p className={P}>
          When you are already losing (between 3% and 20% winning chances), small percentage moves are cramped, so Hindsight judges by centipawn loss instead: 50 or
          more is an inaccuracy, 100 or more is a mistake, and 600 or more is a blunder. Below 3% winning chances, roughly worse than -10, nothing is flagged. At that
          point the engine score is mostly noise, and every move &ldquo;loses&rdquo;.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Blunder vs miss</h2>
        <p className={P}>
          A blunder is something you did. A miss is something you failed to do: you had a chance to punish your opponent, such as a forced mate or a winning shot,
          and did not take it, without losing the game outright. Details are on{" "}
          <Link href="/miss-in-chess" className={A}>
            what a miss is in chess
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Real examples from the Opera Game</h2>
        <p className={P}>
          Morphy&rsquo;s Opera Game (Paris, 1858), reviewed by Hindsight. Black&rsquo;s {num(inaccuracy)} is an {inaccuracy.badge} ({inaccuracy.wBefore}% to{" "}
          {inaccuracy.wAfter}%), and {num(inaccuracy2)} is another. The clearest error is {num(mistake)}.
        </p>
        <div className="mt-8 grid gap-10 lg:grid-cols-[360px_minmax(0,1fr)]">
          <div className="w-full max-w-[360px]">
            <Board id="mistake-example" fen={mistake.fen} move={mistake} flipped={false} />
          </div>
          <div>
            <p className={`${P} mt-0 flex items-center gap-3`}>
              <BadgeIcon badge="mistake" size={28} />
              <span>
                <strong className="text-fg">{BADGE.mistake.label}:</strong> {num(mistake)}
              </span>
            </p>
            <p className={P}>
              Black&rsquo;s winning chances drop from {mistake.wBefore}% to {mistake.wAfter}%: more than 10% lost, less than 28%, so it is a mistake rather than a
              blunder. White answers with a brilliant knight sacrifice.
            </p>
            {mistake.coach && <p className={P}>The coach note on the move reads: &ldquo;{mistake.coach}&rdquo;</p>}
          </div>
        </div>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>How many blunders is normal?</h2>
        <p className={P}>
          There is no fixed number. Stronger players blunder less often, and long, complex, or fast games produce more errors. Mistakes and inaccuracies are
          common in nearly every amateur game, and a single blunder can decide it. What matters more is the trend across your own games, which is what{" "}
          <Link href="/chess-accuracy" className={A}>
            chess accuracy
          </Link>{" "}
          summarizes in one number.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>How to cut blunders in practice</h2>
        <ul className="mt-4 max-w-[60ch] list-disc space-y-2 pl-6 text-lg text-muted">
          <li>Before every move, ask what your opponent&rsquo;s last move threatens, and check every check, capture, and threat they have.</li>
          <li>Check that the piece you are moving was not defending something, and that the square you move to is safe.</li>
          <li>Slow down when the position is sharp or you are winning. Throwing away a won game is the most expensive blunder.</li>
          <li>Review your blunders first, not your best moves. Find the habit behind them, such as hanging pieces or ignoring checks.</li>
          <li>Keep a short list of your repeat errors and look for them in your next game.</li>
        </ul>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Find yours</h2>
        <p className={P}>
          Enter your Chess.com or Lichess username, or paste a game link, on the{" "}
          <Link href="/" className={A}>
            homepage
          </Link>{" "}
          to see every inaccuracy, mistake, and blunder in your own games, with the exact win% lost on each.
        </p>
      </section>
    </ArticleShell>
  );
}
