import Link from "next/link";
import { ArticleShell, A, H2, P, SECTION } from "@/components/ArticleShell";
import { BadgeIcon } from "@/components/BadgeIcon";
import { Board } from "@/components/Board";
import { DEMO } from "@/lib/demo-game";
import { BADGE } from "@/lib/review";
import { pageMeta } from "@/lib/site";

const PATH = "/brilliant-move";
const TITLE = "What makes a move brilliant in chess";
const META_TITLE = "Brilliant Move in Chess: Sacrifice Needed?";
const DESCRIPTION =
  "Can you get a brilliant without sacrificing? How to identify a brilliant move, how rare it is, and the exact rules vs Chess.com. Check your own games free.";

export const metadata = pageMeta(PATH, META_TITLE, DESCRIPTION);

const TH = "border-b border-line px-4 py-3 text-left font-bold";
const TD = "border-b border-line px-4 py-3";

const COMPARISON = [
  ["Brilliant (!!)", "Best (or within 1.5%)", "Under 5%", "Sound piece sacrifice; position not already won"],
  ["Great (!)", "Best", "Under 10%", "Only good move: 2nd-best is ≥10% worse (≥16% out of check)"],
  ["Best", "Best", "0%", "Engine's top choice, quiet or tactical"],
  ["Excellent", "Near best", "Under 3%", "Close to the top line with almost no loss"],
] as const;

// "9... b5" / "10. Nxb5", as the homepage writes moves.
const num = (m: { ply: number; color: string; san: string }) => `${Math.ceil(m.ply / 2)}.${m.color === "black" ? ".." : ""} ${m.san}`;

const byPly = (ply: number) => {
  const m = DEMO.moves.find((x) => x.ply === ply);
  if (!m) throw new Error(`demo ply ${ply} missing`);
  return m;
};

export default function BrilliantMove() {
  const mistake = byPly(18);
  const brilliant = byPly(19);
  const reply = byPly(20);

  return (
    <ArticleShell path={PATH} title={TITLE} description={DESCRIPTION} modified="2026-12-25" updated="December 2026">
      <section className={SECTION}>
        <h2 className={H2}>Does a brilliant move have to be a sacrifice?</h2>
        <p className={P}>
          Yes. On both Chess.com and Hindsight, a brilliant move (<code>!!</code>) must be a sound piece sacrifice — a move that leaves a minor piece, rook, or
          queen en prise while staying the best (or near-best) line in the position. You cannot get a brilliant move without sacrificing material, and a pawn
          sacrifice alone does not count.
        </p>
        <p className={`${P} flex items-center gap-3`}>
          <BadgeIcon badge="brilliant" size={28} />
          <span>
            <strong className="text-fg">{BADGE.brilliant.label}.</strong> {BADGE.brilliant.rule}
          </span>
        </p>
        <p className={P}>
          Simple trades, promotions, pieces that were already trapped, immediate liquidations into insufficient material, and sacrifices you immediately win straight back are excluded. Hindsight Chess reviews your
          Chess.com and Lichess games with{" "}
          <a href="https://stockfishchess.org/" className={A}>
            Stockfish 19
          </a>{" "}
          in your browser using the transparent rule set below.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>The exact rules for a brilliant move</h2>
        <p className={P}>
          Winning chances come from the engine&rsquo;s centipawn score, using the formula on{" "}
          <Link href="/how-it-works" className={A}>
            how it works
          </Link>
          . A move is Brilliant when all six conditions hold:
        </p>
        <ul className="mt-4 max-w-[60ch] list-disc space-y-2 pl-6 text-lg text-muted">
          <li>It is the engine&rsquo;s best move, or ties it.</li>
          <li>It is a piece sacrifice: it risks at least an exchange on a piece that is not a pawn.</li>
          <li>It loses less than 5% of your winning chances.</li>
          <li>You still have at least 45% winning chances after it (it cannot be a desperate blunder in a lost position).</li>
          <li>
            It changes the outcome: either it leaves you with a real advantage (at least 55% winning chances), or it saves an equal or drawn position where the
            second-best move is at least 10% worse (so giving up material in an already-drawn endgame does not count).
          </li>
          <li>
            The position was not already easily won. The engine&rsquo;s second-best line must stay under 85%, so a sacrifice is not credited when any move would
            have won.
          </li>
        </ul>
        <p className={P}>
          There is a near-best variant: a sacrifice that is not the engine&rsquo;s first choice still counts if it stays within 1.5% of the best line, leaves you
          with at least 55% winning chances, and passes the same &ldquo;not already won&rdquo; check.
        </p>
        <p className={P}>
          This follows the same core idea as{" "}
          <a href="https://support.chess.com/en/articles/8572705-how-are-moves-classified-what-is-a-blunder-or-brilliant-etc" className={A}>
            Chess.com&rsquo;s move classification
          </a>
          . The main difference is that Chess.com adjusts how generous the brilliant badge is based on your rating, whereas Hindsight applies one fixed,
          open-source rule across every Chess.com and Lichess game.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Is a brilliant move better than a Best move?</h2>
        <p className={P}>
          No — a brilliant move is not stronger than the engine&rsquo;s Best move. It <em>is</em> the Best move (or within 1.5% of it), distinguished because it
          requires sacrificing a piece. A quiet Best move can be just as accurate objectively; Brilliant simply flags the subset of top moves that are hard to see
          because they give up material.
        </p>
        <div className="mt-6 max-w-[72ch] overflow-x-auto">
          <table className="w-full text-left text-base">
            <caption className="pb-3 text-left text-sm text-muted">How Brilliant compares with Great, Best, and Excellent moves in Hindsight</caption>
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
          A Great move is the other rare one: the only move that keeps your chances.{" "}
          <Link href="/great-move" className={A}>
            How Great moves work
          </Link>
          , or see{" "}
          <Link href="/chess-move-classifications" className={A}>
            all ten classifications
          </Link>
          .
        </p>
        <p className={P}>
          The engine checks Brilliant before Great. If a move is both the only good move and a sound piece sacrifice, it earns Brilliant. If it is the lone move
          that holds or wins the position without giving up material, it earns Great.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>An example: Morphy&rsquo;s {num(brilliant)}</h2>
        <div className="mt-8 grid gap-10 lg:grid-cols-[360px_minmax(0,1fr)]">
          <div className="w-full max-w-[360px]">
            <Board id="brilliant-example" fen={brilliant.fen} move={brilliant} flipped={false} />
          </div>
          <div>
            <p className={`${P} mt-0`}>
              In the Opera Game (Morphy, Paris 1858), Black played {num(mistake)}, a {mistake.badge}: winning chances fell from {mistake.wBefore}% to{" "}
              {mistake.wAfter}% for Black. White answered {num(brilliant)}.
            </p>
            <p className={P}>
              Hindsight marks it {BADGE[brilliant.badge].label}. White had {brilliant.wBefore}% winning chances before the move and {brilliant.wAfter}% after, so
              nothing was lost, and the move matched the engine&rsquo;s first choice. The knight lands on a square Black can take, and Black did: {num(reply)} came
              next.
            </p>
            {brilliant.coach && <p className={P}>The coach note on the move reads: &ldquo;{brilliant.coach}&rdquo;</p>}
          </div>
        </div>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>How hard is it to get a brilliant move in chess?</h2>
        <p className={P}>
          Very hard: only about 1 game in 18 has one. We counted 231 Chess.com and Lichess games of at least 10 moves, reviewed on Hindsight from December 17 to
          25, 2026, and 13 of them (5.6%) had a brilliant move by either player. For a single player, that is about a 3% chance per game, or 1 game in 33.
        </p>
        <p className={P}>
          Treat this as a rough rate. The sample is small, it only includes games people chose to review, and it uses the rules above, so Chess.com may count some
          moves differently. The real share is likely between 3% and 9% of games.
        </p>
        <p className={P}>
          Brilliant moves are rare because two conditions have to overlap on the same move: it has to be the engine&rsquo;s top (or near-top) choice, and it has to
          sacrifice a piece in a position that is not already decided. Most best moves are quiet or win material, and most sacrifices are unsound.
        </p>
        <p className={P}>
          Great moves (<code>!</code>) are noticeably more common than brilliant moves because they do not require a sacrifice. Any sharp tactical position where
          only one move keeps your advantage — such as a precise defense out of check or a single winning fork — can produce a Great move, whereas Brilliant
          requires putting real material on the line.
        </p>
        <p className={P}>
          If you want to spot more of them in your own games, look for forcing checks, captures, and threats whenever your opponent leaves their king in the center
          or pieces undefended — especially in balanced positions where a quiet move would let them consolidate.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>How to identify a brilliant move in your games</h2>
        <p className={P}>
          <Link href="/" className={A}>Review a game</Link> and open the key moments. Brilliant and great moves are listed there next to your costliest errors. For the
          full routine, see <Link href="/how-to-review-a-chess-game" className={A}>how to review a chess game</Link>, and for how the rest of the verdicts feed your
          score, see <Link href="/chess-accuracy" className={A}>how chess accuracy works</Link>.
        </p>
      </section>
    </ArticleShell>
  );
}
