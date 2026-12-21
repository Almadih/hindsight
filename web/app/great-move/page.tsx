import Link from "next/link";
import { ArticleShell, A, H2, P, SECTION } from "@/components/ArticleShell";
import { BadgeIcon } from "@/components/BadgeIcon";
import { Board } from "@/components/Board";
import { DEMO } from "@/lib/demo-game";
import { BADGE } from "@/lib/review";
import { pageMeta } from "@/lib/site";

const PATH = "/great-move";
const TITLE = "What is a great move in chess?";
const META_TITLE = "What Is a Great Move in Chess? Rules & Rarity";
const DESCRIPTION =
  "A great move (!) is the only move that holds: every alternative is at least 10% worse. How rare it is, great vs best, and a free check of your own games.";

export const metadata = pageMeta(PATH, META_TITLE, DESCRIPTION);

const TH = "border-b border-line px-4 py-3 text-left font-bold";
const TD = "border-b border-line px-4 py-3";

const COMPARISON = [
  ["Great (!)", "Best", "Under 10%", "The only good move: 2nd-best is ≥10% worse (≥16% out of check)"],
  ["Brilliant (!!)", "Best (or within 1.5%)", "Under 5%", "Sound piece sacrifice; position not already won"],
  ["Best", "Best", "0%", "Engine's top choice; other moves may be nearly as good"],
] as const;

// "7. Qb3", as the homepage writes moves.
const num = (m: { ply: number; color: string; san: string }) => `${Math.ceil(m.ply / 2)}.${m.color === "black" ? ".." : ""} ${m.san}`;

const GREAT = DEMO.moves.find((m) => m.badge === "great");

export default function GreatMove() {
  return (
    <ArticleShell path={PATH} title={TITLE} description={DESCRIPTION} modified="2026-12-21" updated="December 2026">
      <section className={SECTION}>
        <h2 className={H2}>What is a great move in chess?</h2>
        <p className={P}>
          A great move (<code>!</code>) is the only good move in a position. It is the engine&rsquo;s best move, and every alternative is at least 10% worse in
          winning chances, so a single slip would have thrown away the advantage or the game.
        </p>
        <p className={`${P} flex items-center gap-3`}>
          <BadgeIcon badge="great" size={28} />
          <span>
            <strong className="text-fg">{BADGE.great.label}.</strong> {BADGE.great.rule}
          </span>
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>The exact rules for a great move</h2>
        <p className={P}>
          Winning chances come from Stockfish&rsquo;s centipawn score, using the formula on{" "}
          <Link href="/how-it-works" className={A}>
            how it works
          </Link>
          . A move is Great when all of these hold:
        </p>
        <ul className="mt-4 max-w-[60ch] list-disc space-y-2 pl-6 text-lg text-muted">
          <li>It is the engine&rsquo;s best move.</li>
          <li>It is the only good move: the second-best move is at least 10% worse (at least 16% worse if you were in check).</li>
          <li>You keep at least 35% winning chances after it.</li>
          <li>The position was not already easily won (under 75% before).</li>
          <li>It loses less than 10% of your winning chances.</li>
        </ul>
        <p className={P}>
          Hindsight is an independent tool, not Chess.com and not affiliated with it. It uses the same ten labels as Chess.com Game Review, with thresholds
          calibrated to match but fixed and published. See{" "}
          <Link href="/chess-move-classifications" className={A}>
            all chess move classifications
          </Link>{" "}
          for the full list.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>What does not count as a great move</h2>
        <p className={P}>Some moves are forced or obvious, so they are never marked Great even when they are the only good move:</p>
        <ul className="mt-4 max-w-[60ch] list-disc space-y-2 pl-6 text-lg text-muted">
          <li>Simple recaptures.</li>
          <li>Free captures of undefended pieces.</li>
          <li>Continuing a forced mate that already existed, or the checkmating move itself.</li>
        </ul>
        <p className={P}>These are shown as Best instead, since finding them takes no insight.</p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>How rare is a great move in chess?</h2>
        <p className={P}>
          Uncommon. A great move needs a position with exactly one good move, and most positions are more forgiving: several moves keep the evaluation about the
          same, so the best move has near-equals and does not qualify. Great moves show up in sharp moments, such as a precise defense out of check, a lone
          move that holds a worse position, or the single tactic that keeps a win alive.
        </p>
        <p className={P}>
          They also need to come from a position that is still open to doubt, because a position already easily won does not qualify. How many you see in a game
          depends on how sharp it was, so a quiet game may have none.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Is great better than best in chess?</h2>
        <p className={P}>
          All three are the engine&rsquo;s top choice. The difference is what makes the move stand out. Best means no other move is better. Great means every
          other move is clearly worse. Brilliant means a sound piece sacrifice; the details are on{" "}
          <Link href="/brilliant-move" className={A}>
            what makes a move brilliant
          </Link>
          .
        </p>
        <div className="mt-6 max-w-[72ch] overflow-x-auto">
          <table className="w-full text-left text-base">
            <caption className="pb-3 text-left text-sm text-muted">How Great compares with Brilliant and Best moves in Hindsight</caption>
            <thead>
              <tr>
                <th scope="col" className={TH}>
                  Verdict
                </th>
                <th scope="col" className={TH}>
                  Engine rank
                </th>
                <th scope="col" className={TH}>
                  Win% lost
                </th>
                <th scope="col" className={TH}>
                  What makes it special
                </th>
              </tr>
            </thead>
            <tbody>
              {COMPARISON.map(([verdict, rank, lost, note]) => (
                <tr key={verdict}>
                  <th scope="row" className={`${TD} font-bold text-fg`}>
                    {verdict}
                  </th>
                  <td className={TD}>{rank}</td>
                  <td className={`${TD} font-mono`}>{lost}</td>
                  <td className={TD}>{note}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <p className={P}>
          The engine checks Brilliant before Great. A move that is both the only good move and a sound piece sacrifice is marked Brilliant.
        </p>
      </section>

      {GREAT && (
        <section className={SECTION}>
          <h2 className={H2}>An example: Morphy&rsquo;s {num(GREAT)}</h2>
          <div className="mt-8 grid gap-10 lg:grid-cols-[360px_minmax(0,1fr)]">
            <div className="w-full max-w-[360px]">
              <Board id="great-example" fen={GREAT.fen} move={GREAT} flipped={false} />
            </div>
            <div>
              <p className={`${P} mt-0 flex items-center gap-3`}>
                <BadgeIcon badge="great" size={28} />
                <span>
                  <strong className="text-fg">{BADGE.great.label}:</strong> {num(GREAT)}
                </span>
              </p>
              <p className={P}>
                In the Opera Game (Morphy, Paris 1858), Black&rsquo;s previous move left two weak points. White&rsquo;s queen goes to b3 and hits both b7 and
                f7. White goes from {GREAT.wBefore}% to {GREAT.wAfter}% winning chances, and no other move keeps that edge, so Hindsight marks it{" "}
                {BADGE.great.label}.
              </p>
            </div>
          </div>
        </section>
      )}

      <section className={SECTION}>
        <h2 className={H2}>How to find your own great moves</h2>
        <p className={P}>
          Enter a Chess.com or Lichess username, or paste a game link, on the{" "}
          <Link href="/" className={A}>
            homepage
          </Link>{" "}
          and Hindsight reviews the game in your browser. Great moves are labeled on the move list next to your errors. To improve your odds, slow down when you
          are in check or the position is tense, and look for the one move that holds everything together.
        </p>
      </section>
    </ArticleShell>
  );
}
