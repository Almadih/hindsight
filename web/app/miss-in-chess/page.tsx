import Link from "next/link";
import { ArticleShell, A, H2, P, SECTION } from "@/components/ArticleShell";
import { BadgeIcon } from "@/components/BadgeIcon";
import { BADGE } from "@/lib/review";
import { pageMeta } from "@/lib/site";

const PATH = "/miss-in-chess";
const TITLE = "What is a miss in chess?";
const META_TITLE = "Miss in Chess: Missed Wins in Game Review";
const DESCRIPTION =
  "A miss in chess is a missed win: a chance to punish your opponent that you let slip. The four exact rules, miss vs blunder, and a free check of your games.";

export const metadata = pageMeta(PATH, META_TITLE, DESCRIPTION);

const TH = "border-b border-line px-4 py-3 text-left font-bold";
const TD = "border-b border-line px-4 py-3";

const COMPARISON = [
  ["Miss", "You had a chance to punish (a mate, or an opponent slip) and did not take it", "35% or more", "Miss"],
  ["Miss-like error", "Same lost chance, but you end up clearly worse", "Under 35%", "Blunder (or mistake)"],
] as const;

export default function MissInChess() {
  return (
    <ArticleShell path={PATH} title={TITLE} description={DESCRIPTION} modified="2026-12-21" updated="December 2026">
      <section className={SECTION}>
        <h2 className={H2}>What is a miss in chess?</h2>
        <p className={P}>
          A miss is a missed win, or more broadly a failure to punish. Your opponent slipped (or you had a winning shot or a mate on the board) and you did not take it, but you are not losing
          because of it. You are still in the game; you just let a better result get away.
        </p>
        <p className={`${P} flex items-center gap-3`}>
          <BadgeIcon badge="miss" size={28} />
          <span>
            <strong className="text-fg">{BADGE.miss.label}.</strong> {BADGE.miss.rule}
          </span>
        </p>
        <p className={P}>
          Hindsight Chess is not Chess.com and is not affiliated with it, but it uses the same label set, including Miss. The thresholds below are Hindsight&rsquo;s
          own, calibrated to match Chess.com&rsquo;s review.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>The four ways a move becomes a miss</h2>
        <p className={P}>
          Winning chances (win%) come from the engine&rsquo;s score, using the formula on{" "}
          <Link href="/how-it-works" className={A}>
            how it works
          </Link>
          . In every case below you must still have at least 35% winning chances after your move; otherwise it is a blunder instead.
        </p>
        <ol className="mt-4 max-w-[60ch] list-decimal space-y-3 pl-6 text-lg text-muted">
          <li>
            <strong className="text-fg">You missed mate in 1.</strong> Checkmate was available on the board and you played something else. Dropping a mate in 2 so
            that it is no longer a short mate also counts.
          </li>
          <li>
            <strong className="text-fg">You had a forced mate a human could see, and lost it.</strong> The win was there and clear enough to find, but your move
            let it slip.
          </li>
          <li>
            <strong className="text-fg">Your opponent slipped and you gave it straight back.</strong> They lost at least 10% on their move, you were at 55% or
            better, and your reply gave back at least 10%.
          </li>
          <li>
            <strong className="text-fg">You missed a unique winning shot.</strong> The second-best move was at least 18% worse, you were at 65% or better, and you
            lost at least 12%.
          </li>
        </ol>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Miss vs blunder</h2>
        <p className={P}>
          The difference is where you end up. A blunder loses 28% or more of your winning chances. A miss is a lost opportunity that leaves you still at 35% or
          more, so the game is far from decided. The same lost chance that drops you under 35% is labeled a blunder (or mistake) instead.
        </p>
        <div className="mt-6 max-w-[72ch] overflow-x-auto">
          <table className="w-full text-left text-base">
            <caption className="pb-3 text-left text-sm text-muted">How a failed chance is labeled in Hindsight</caption>
            <thead>
              <tr>
                <th scope="col" className={TH}>
                  Label
                </th>
                <th scope="col" className={TH}>
                  What happened
                </th>
                <th scope="col" className={TH}>
                  Win% after your move
                </th>
                <th scope="col" className={TH}>
                  Result
                </th>
              </tr>
            </thead>
            <tbody>
              {COMPARISON.map(([label, what, after, result]) => (
                <tr key={label}>
                  <th scope="row" className={`${TD} font-bold text-fg`}>
                    {label}
                  </th>
                  <td className={TD}>{what}</td>
                  <td className={`${TD} font-mono`}>{after}</td>
                  <td className={TD}>{result}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <p className={P}>
          For the percentage bands of the other labels, see{" "}
          <Link href="/blunder-mistake-inaccuracy" className={A}>
            blunder, mistake, and inaccuracy
          </Link>{" "}
          and the full list on{" "}
          <Link href="/chess-move-classifications" className={A}>
            chess move classifications
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Why a miss is not counted as harshly</h2>
        <p className={P}>
          A miss is the absence of a great move, not a bad one. You did not hang a piece or walk into a mating net; you simply did not find the best continuation,
          and you are still in a playable position. Treating that like a blunder would punish you for something your opponent also had to survive. That is why it
          sits in its own category: it tells you where you left a win on the table without pretending the game was lost.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>How to stop missing chances</h2>
        <p className={P}>Misses usually come from relaxing right after your opponent errs. A short habit fixes most of them:</p>
        <ul className="mt-4 max-w-[60ch] list-disc space-y-2 pl-6 text-lg text-muted">
          <li>After every opponent move, ask what changed. What did that move leave undefended or open?</li>
          <li>Check forcing moves first: every check, then every capture, then every threat, for both sides.</li>
          <li>When the position suddenly feels easy, slow down. Look for a mate before a safe-looking move.</li>
          <li>If your opponent just made an odd move, assume it is a mistake and look for how to punish it.</li>
        </ul>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Find your own misses</h2>
        <p className={P}>
          <Link href="/" className={A}>
            Enter your Chess.com or Lichess username, or paste a game link
          </Link>{" "}
          on the homepage, and Hindsight reviews the game in your browser. Your misses are listed with the rest of your key moments, so you can see exactly where a
          win slipped away.
        </p>
      </section>
    </ArticleShell>
  );
}
