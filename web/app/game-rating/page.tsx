import Link from "next/link";
import { A, ArticleShell, H2, P, SECTION } from "@/components/ArticleShell";
import { pageMeta } from "@/lib/site";

const PATH = "/game-rating";
const TITLE = "Chess game rating: what your one-game Elo estimate means";
const META_TITLE = "Chess Game Rating: How the One-Game Elo Is Estimated";
const DESCRIPTION =
  "What a chess game rating is, how Hindsight estimates Elo from one game for rated and unrated games, expected accuracy by rating, and how accurate it really is.";

export const metadata = pageMeta(PATH, META_TITLE, DESCRIPTION);

const TH = "border-b border-line px-4 py-3 text-left font-bold";
const TD = "border-b border-line px-4 py-3";

// Base curve from api/src/review/elo.py expected_accuracy; time-control shifts: bullet -4, blitz -1, rapid/classical +0.5.
const EXPECTED = [
  ["400", "60.5", "61.0", "59.5", "56.5"],
  ["800", "67.9", "68.4", "66.9", "63.9"],
  ["1200", "73.5", "74.0", "72.5", "69.5"],
  ["1600", "77.6", "78.1", "76.6", "73.6"],
  ["2000", "80.6", "81.1", "79.6", "76.6"],
  ["2400", "82.9", "83.4", "81.9", "78.9"],
  ["2800", "84.6", "85.1", "83.6", "80.6"],
] as const;

export default function GameRating() {
  return (
    <ArticleShell path={PATH} title={TITLE} description={DESCRIPTION} modified="2026-12-11" updated="December 2026">
      <section className={SECTION}>
        <h2 className={H2}>What is a chess game rating?</h2>
        <p className={P}>
          A game rating is an estimate of the strength you played at in one game. It is built from your{" "}
          <Link href="/chess-accuracy" className={A}>
            accuracy
          </Link>{" "}
          and the quality of your moves, and anchored to the players&rsquo; ratings when they are known. It answers &ldquo;how well did I play today?&rdquo;, not
          &ldquo;what is my rating?&rdquo;.
        </p>
        <p className={P}>
          Hindsight shows one for every game it reviews. It is Hindsight&rsquo;s own estimate, shaped to look like the game rating in Chess.com Game Review. It is not
          Chess.com&rsquo;s number, and Hindsight is not affiliated with Chess.com. The result is rounded to the nearest 10 and kept between 100 and 3400.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>How the estimate is calculated</h2>
        <p className={P}>
          There are two cases, depending on whether the game carries player ratings. Games imported by username or game link are normally rated. A pasted PGN may
          not be.
        </p>
        <h3 className="mt-8 text-xl font-bold text-fg">Rated games</h3>
        <p className={P}>
          The rating starts from the players&rsquo; ratings in the PGN and compares your accuracy with the accuracy expected for that rating and time control (table
          below). Four more signals adjust it:
        </p>
        <ul className="mt-4 max-w-[60ch] list-disc space-y-2 pl-6 text-lg text-muted">
          <li>Move quality: your best-move rate and your error rate against what is typical at that level.</li>
          <li>The result, measured against what the two ratings predicted. Beating a stronger player counts for more than beating a weaker one.</li>
          <li>Your opponent&rsquo;s accuracy. A win or loss that your accuracy contradicts, like a flagged clock or a swindle, is discounted.</li>
          <li>Game length: games under 14 non-book moves are dampened, so a short game cannot swing the number far.</li>
        </ul>
        <h3 className="mt-8 text-xl font-bold text-fg">Unrated and pasted PGNs</h3>
        <p className={P}>
          With no ratings in the PGN, there is nothing to anchor to. Hindsight estimates strength from the game alone, between 100 and 3300, using your accuracy,
          best-move rate, error rate, your opponent&rsquo;s accuracy, the result, and the number of moves. Expect this version to be rougher, because it has less to
          go on.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Expected accuracy by rating</h2>
        <p className={P}>
          The expected-accuracy curve is calibrated to Chess.com Game Reviews. Play above the curve for your rating and the game rating goes above your rating. Play
          below it and the game rating drops. Faster time controls shift the curve down: &minus;4% in bullet, &minus;1% in blitz, and +0.5% in rapid and classical.
        </p>
        <div className="mt-6 max-w-[68ch] overflow-x-auto">
          <table className="w-full text-left text-base">
            <caption className="pb-3 text-left text-sm text-muted">Expected game accuracy (%) by rating and time control</caption>
            <thead>
              <tr>
                <th scope="col" className={TH}>
                  Rating
                </th>
                <th scope="col" className={TH}>
                  No time shift
                </th>
                <th scope="col" className={TH}>
                  Rapid / classical
                </th>
                <th scope="col" className={TH}>
                  Blitz
                </th>
                <th scope="col" className={TH}>
                  Bullet
                </th>
              </tr>
            </thead>
            <tbody>
              {EXPECTED.map(([elo, base, rapid, blitz, bullet]) => (
                <tr key={elo}>
                  <th scope="row" className={`${TD} font-normal`}>
                    {elo}
                  </th>
                  <td className={`${TD} font-mono`}>{base}</td>
                  <td className={`${TD} font-mono`}>{rapid}</td>
                  <td className={`${TD} font-mono`}>{blitz}</td>
                  <td className={`${TD} font-mono`}>{bullet}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <p className={P}>
          The curve flattens at the top, so each extra point of accuracy is worth more rating at 2000 than at 800. For how accuracy itself is computed, and how it
          compares with Chess.com on real games, see{" "}
          <Link href="/chess-accuracy" className={A}>
            how chess accuracy works
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Why one game swings</h2>
        <p className={P}>
          Hindsight caps how far a rated game can move from the anchor, but the estimate still moves a lot from game to game. Three things drive it.
        </p>
        <ul className="mt-4 max-w-[60ch] list-disc space-y-2 pl-6 text-lg text-muted">
          <li>
            Game length. A quiet 20-move game can score high accuracy because every move is obvious. Very short games are dampened for that reason.
          </li>
          <li>
            Opponent strength. Your rating is mostly your own, with a small pull toward your opponent&rsquo;s rating, never more than 50 points. A big gap
            does not give a free boost to the underdog or punish the favorite. The result handles that.
          </li>
          <li>The result. Scoring better than the ratings predicted lifts the estimate. Scoring worse lowers it.</li>
        </ul>
        <p className={P}>
          A single blunder can also pull accuracy down. The move labels behind it are explained in{" "}
          <Link href="/chess-move-classifications" className={A}>
            chess move classifications
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Game rating vs your real rating vs performance rating</h2>
        <p className={P}>
          Your real rating is a long-run average over many games. A performance rating is a one-event figure, based on your opponents and your score. A game rating
          is closer to a performance rating than to your real rating, but it uses the quality of your moves as well as the result.
        </p>
        <p className={P}>
          Is it accurate? Treat it as a rough signal, not a measurement. One game is noisy: tactics, opening familiarity, and tilt all show up in it. A game rating
          far above your rating usually means a clean game, not that you got stronger. Look at the average over ten or twenty games before drawing conclusions.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>How to get your game rating</h2>
        <p className={P}>
          <Link href="/" className={A}>
            Enter your username or paste a game link on the homepage
          </Link>{" "}
          to review a Chess.com or Lichess game in your browser. The game rating appears with the accuracy for both players. The exact win-chances formula is on{" "}
          <Link href="/how-it-works" className={A}>
            how it works
          </Link>
          .
        </p>
      </section>
    </ArticleShell>
  );
}
