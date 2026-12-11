import Link from "next/link";
import { ArticleShell, A, H2, P, SECTION } from "@/components/ArticleShell";
import { BadgeIcon } from "@/components/BadgeIcon";
import { BADGE, BADGE_ORDER } from "@/lib/review";
import type { Badge } from "@/lib/types";
import { pageMeta } from "@/lib/site";

const PATH = "/chess-move-classifications";
const TITLE = "Chess move classifications explained";
const META_TITLE = "Chess Move Classifications: Brilliant to Blunder";
const DESCRIPTION =
  "All 10 chess move classifications, from Brilliant to Blunder: the symbols (!!, !, ?!, ?, ??), the exact win% each one loses, and how Best, Excellent and Good differ.";

export const metadata = pageMeta(PATH, META_TITLE, DESCRIPTION);

const TH = "border-b border-line px-4 py-3 text-left font-bold";
const TD = "border-b border-line px-4 py-3";

// Symbol and win% lost per label, from api/src/review/classify.py.
const DETAIL: Record<Badge, { symbol: string; lost: string }> = {
  brilliant: { symbol: "!!", lost: "Under 5%" },
  great: { symbol: "!", lost: "Under 10%" },
  best: { symbol: "—", lost: "Top move (within 5 centipawns)" },
  excellent: { symbol: "—", lost: "Under 3%" },
  good: { symbol: "—", lost: "3–5%" },
  book: { symbol: "—", lost: "Not measured" },
  inaccuracy: { symbol: "?!", lost: "5–10%" },
  mistake: { symbol: "?", lost: "10–28%" },
  miss: { symbol: "—", lost: "Depends on the missed chance" },
  blunder: { symbol: "??", lost: "28% or more" },
};

export default function ChessMoveClassifications() {
  return (
    <ArticleShell path={PATH} title={TITLE} description={DESCRIPTION} modified="2026-12-11" updated="December 2026">
      <section className={SECTION}>
        <h2 className={H2}>The 10 move classifications</h2>
        <p className={P}>
          In order from best to worst, chess engines label a move Brilliant, Great, Best, Excellent, Good, Book, Inaccuracy, Mistake, Miss, or Blunder. Almost all of
          them come from one number: how much winning chance the move loses compared with the engine&rsquo;s best move.
        </p>
        <p className={P}>
          Hindsight uses the same 10 labels as Chess.com Game Review. It is not Chess.com and is not affiliated with it. Its thresholds are its own, calibrated to
          match Chess.com&rsquo;s results. Winning chances come from the engine&rsquo;s centipawn score, using the formula on{" "}
          <Link href="/how-it-works" className={A}>
            how it works
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Every classification, its symbol, and its threshold</h2>
        <div className="mt-6 max-w-[72ch] overflow-x-auto">
          <table className="w-full text-left text-base">
            <caption className="pb-3 text-left text-sm text-muted">Hindsight move classifications, with annotation symbols and win% lost</caption>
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
                  Rule
                </th>
              </tr>
            </thead>
            <tbody>
              {BADGE_ORDER.map((b) => (
                <tr key={b}>
                  <th scope="row" className={`${TD} font-bold text-fg`}>
                    <span className="flex items-center gap-3">
                      <BadgeIcon badge={b} size={24} />
                      {BADGE[b].label}
                    </span>
                  </th>
                  <td className={`${TD} font-mono`}>{DETAIL[b].symbol}</td>
                  <td className={`${TD} font-mono`}>{DETAIL[b].lost}</td>
                  <td className={TD}>{BADGE[b].rule}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <p className={P}>
          The symbols are the traditional annotation marks from chess notation. Only five labels have one; Best, Excellent, Good, Book, and Miss are shown by the
          badge alone.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Best vs Excellent vs Good</h2>
        <p className={P}>
          These three are the &ldquo;fine&rdquo; moves, separated only by how much they cost. Best is the engine&rsquo;s top choice, or within 5 centipawns of it.
          Excellent loses under 3% winning chances. Good loses 3–5%. An only legal move is also shown as Best. So the difference between an excellent and a good
          move is a few percent of winning chance, which rarely changes the game.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>What does a book move mean?</h2>
        <p className={P}>
          A book move is a known opening theory move. It is checked first, before any other label, and it is not scored by win% lost. Playing a book move means
          you followed the opening as it is normally played, not that the engine rates it best.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Inaccuracy, mistake, and blunder</h2>
        <p className={P}>
          An inaccuracy loses 5–10% winning chances, a mistake 10–28%, and a blunder 28% or more. A blunder is also any move that walks into a forced mate a human
          could see, or that stalemates or forces a draw from a winning position. For the full breakdown, see{" "}
          <Link href="/blunder-mistake-inaccuracy" className={A}>
            blunder vs mistake vs inaccuracy
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Miss</h2>
        <p className={P}>
          A miss is a failure to punish, not a move that loses the game outright. Examples: missing a mate in 1, losing a forced mate a human could see, or giving
          back 10% or more right after your opponent lost 10% or more. See{" "}
          <Link href="/miss-in-chess" className={A}>
            what a miss in chess means
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Brilliant and Great</h2>
        <p className={P}>
          Both are special cases of a best move. Brilliant (<code>!!</code>) is a sound piece sacrifice that loses under 5% and leaves you at 45% or better, in a
          position that was not already easily won. Great (<code>!</code>) is the only good move: the second-best move is at least 10% worse (16% if you were in
          check). Read more on{" "}
          <Link href="/brilliant-move" className={A}>
            brilliant moves
          </Link>{" "}
          and{" "}
          <Link href="/great-move" className={A}>
            great moves
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Losing positions are judged differently</h2>
        <p className={P}>
          When your winning chances are already between 3% and 20%, small percentage swings say little. Hindsight switches to centipawn loss there: 50 or more is an
          inaccuracy, 100 or more a mistake, and 600 or more a blunder. Below 3% winning chances, errors are not flagged, since the engine&rsquo;s score is mostly
          noise.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>How accuracy and game rating use these</h2>
        <p className={P}>
          Your accuracy score is built from how much winning chance each move lost, and the labels count the same moves in plain words. Game rating then combines
          accuracy with best-move rate, error rate, and the result. See{" "}
          <Link href="/chess-accuracy" className={A}>
            how chess accuracy works
          </Link>{" "}
          and{" "}
          <Link href="/game-rating" className={A}>
            how game rating works
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>See the labels on your own games</h2>
        <p className={P}>
          Enter a Chess.com or Lichess username, or paste a game link, on the{" "}
          <Link href="/" className={A}>
            homepage
          </Link>{" "}
          to get every move classified in your browser.
        </p>
      </section>
    </ArticleShell>
  );
}
