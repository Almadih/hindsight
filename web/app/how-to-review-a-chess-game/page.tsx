import Link from "next/link";
import { ArticleShell, A, H2, P, SECTION } from "@/components/ArticleShell";
import { QUALITY_DEPTH } from "@/lib/engine/pool";
import { APK_URL, pageMeta } from "@/lib/site";

const PATH = "/how-to-review-a-chess-game";
const TITLE = "How to review a chess game";
const META_TITLE = "How to Review a Chess Game (Step-by-Step)";
const DESCRIPTION =
  "A 10-minute method to review your chess games and actually improve: spot the turning point, retry blunders before seeing the engine, and track patterns.";

export const metadata = pageMeta(PATH, META_TITLE, DESCRIPTION);

export default function HowToReviewAChessGame() {
  return (
    <ArticleShell path={PATH} title={TITLE} description={DESCRIPTION} modified="2026-12-27" updated="December 2026">
      <section className={SECTION}>
        <p className={P}>
          Reviewing a chess game does not mean clicking through every engine arrow for an hour. A useful review takes ten minutes and focuses on the one or two
          moments that actually decided the game. Below is a practical six-step routine you can run for free on any Chess.com, Lichess, or over-the-board game
          with{" "}
          <Link href="/" className={A}>
            Hindsight Chess
          </Link>{" "}
          — no account required.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>1. Do a 2-minute pass without the engine</h2>
        <p className={P}>
          Before you look at a single evaluation number, replay the game while your memory is still fresh. Ask yourself two questions: where did you stop knowing
          what to do, and which move felt uncomfortable? Writing down one or two candidate moments first keeps the engine from doing all the thinking for you.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>2. Run Stockfish on the game</h2>
        <p className={P}>
          Next, bring in an engine to check your instincts. On the{" "}
          <Link href="/" className={A}>
            home page
          </Link>
          , pick <strong>Chess.com</strong> or <strong>Lichess</strong>, enter your username, and select a recent game — or choose{" "}
          <strong>or paste a PGN</strong> for an over-the-board game.{" "}
          <a href="https://stockfishchess.org/" className={A}>
            Stockfish 19
          </a>{" "}
          runs locally in your browser at Quick (depth {QUALITY_DEPTH.quick}), Standard (depth {QUALITY_DEPTH.standard}), or Deep (depth {QUALITY_DEPTH.deep}),
          with up to 60 free reviews a day.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>3. Find the first turning point on the graph</h2>
        <p className={P}>
          Skip minor opening inaccuracies at first and look at the evaluation graph for the first big cliff. In most club and online games, one mistake shifts the
          game from equal to lost, and the blunders that follow happen because the position is already collapsing. Click that drop on the graph — or open the{" "}
          <strong>Summary</strong> tab to jump straight through the key moments with <kbd>N</kbd> and <kbd>P</kbd>.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>4. Retry your mistakes before seeing the answer</h2>
        <p className={P}>
          Passively watching engine lines feels productive, but active recall is what sticks. On every mistake or blunder, Hindsight keeps the best move hidden
          at first so you can try to solve the position yourself. Press <strong>Retry this move</strong> and play your candidate on the board; only after testing
          your own idea should you press <strong>Show answer</strong> and <strong>Play the best line</strong> to see why the engine&rsquo;s move works.
        </p>
        <p className={P}>
          To dig further into one position, press <strong>Analyze position</strong> to open it in the{" "}
          <Link href="/position" className={A}>
            position analyzer
          </Link>{" "}
          and try other ideas, with Stockfish judging each move.
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>5. Separate tactical misses from pattern errors</h2>
        <p className={P}>
          Every move gets one of ten verdicts, from Brilliant to Blunder, plus short AI coach notes on key moments (treat the notes as a second opinion alongside
          the engine line). Group your errors by cause rather than just move quality:
        </p>
        <ul className="mt-4 max-w-[60ch] list-disc space-y-2 pl-6 text-lg text-muted">
          <li>
            <strong className="text-fg">Opening:</strong> Did you leave book early or fall into a recurring trap?
          </li>
          <li>
            <strong className="text-fg">Tactics:</strong> Did you miss a fork, pin, back-rank mate, or undefended piece?
          </li>
          <li>
            <strong className="text-fg">Endgame:</strong> Did you drop a winning king-and-pawn or rook ending under time pressure?
          </li>
        </ul>
        <p className={P}>
          For how the move verdicts work, see{" "}
          <Link href="/brilliant-move" className={A}>
            what makes a move brilliant
          </Link>{" "}
          and the full ladder on{" "}
          <Link href="/how-it-works" className={A}>
            how it works
          </Link>
          .
        </p>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>6. Pick one lesson and ignore the rest</h2>
        <p className={P}>
          Check your accuracy score and verdict counts in the Summary tab, but do not obsess over one game&rsquo;s percentage —{" "}
          <Link href="/chess-accuracy" className={A}>
            how chess accuracy works
          </Link>{" "}
          explains why sharp games naturally score lower than quiet ones. Walk away with one concrete habit to test in your next game (for example, &ldquo;check
          opponent checks before pushing an f-pawn&rdquo;).
        </p>
        <p className={P}>
          You can press <strong>Share</strong> to send a review link to a friend or coach, <strong>Re-analyze</strong> at a deeper setting, or review on your
          phone with the{" "}
          <a href={APK_URL} className={A}>
            free Android app
          </a>
          .
        </p>
      </section>
    </ArticleShell>
  );
}
