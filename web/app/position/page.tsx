import Link from "next/link";
import { Suspense } from "react";
import { A, H2, P, SECTION } from "@/components/ArticleShell";
import { JsonLd } from "@/components/JsonLd";
import { PositionAnalyzer } from "@/components/PositionAnalyzer";
import { pageMeta, SITE } from "@/lib/site";

const DESCRIPTION =
  "Free chess position analyzer: set up a board or paste a FEN and Stockfish runs in your browser. See the eval and best line, play it out, share. No account.";

export const metadata = pageMeta("/position", "Chess Position Analyzer & FEN Board Editor", DESCRIPTION);

// One list feeds both the visible FAQ and the FAQPage schema.
const FAQ = [
  { q: "Is the position analyzer free?", a: "Yes. There is no account and no sign-up, and the engine runs on your own device." },
  {
    q: "How do I analyze a FEN?",
    a: "Paste it into the FEN box, or press Paste FEN, then press Analyze. The board updates as soon as the FEN is readable.",
  },
  { q: "Which engine does it use?", a: "Stockfish 19, running in your browser. Choose Quick, Standard or Deep search depth." },
  {
    q: "Why can’t I analyze my position?",
    a: "Each side needs exactly one king, pawns can’t stand on the first or last rank, and the side that just moved can’t be in check. The message above the Analyze button says what is wrong.",
  },
  {
    q: "Can I share a position?",
    a: "Yes. Share link copies a URL that opens the position currently on the board. It does not include the moves that led there.",
  },
  { q: "Where is my history saved?", a: "Only in this browser. You can filter it and delete entries." },
];

const URL = `${SITE}/position`;
const JSON_LD = {
  "@context": "https://schema.org",
  "@graph": [
    {
      "@type": "WebApplication",
      name: "Chess Position Analyzer",
      url: URL,
      applicationCategory: "GameApplication",
      operatingSystem: "Any",
      isAccessibleForFree: true,
      offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
      description: DESCRIPTION,
      featureList: ["Board editor with drag-and-drop", "Legal move indicators", "FEN paste and copy", "Stockfish 19 in the browser", "Evaluation, best-move arrow and best line", "Play out lines", "Shareable position links", "Local position history"],
    },
    {
      "@type": "FAQPage",
      mainEntity: FAQ.map(({ q, a }) => ({ "@type": "Question", name: q, acceptedAnswer: { "@type": "Answer", text: a } })),
    },
    {
      "@type": "BreadcrumbList",
      itemListElement: [
        { "@type": "ListItem", position: 1, name: "Home", item: `${SITE}/` },
        { "@type": "ListItem", position: 2, name: "Chess Position Analyzer", item: URL },
      ],
    },
  ],
};

export default function Position() {
  return (
    <main className="mx-auto w-full max-w-[1240px] px-3 pt-5 pb-28 sm:px-5 lg:pb-16">
      <JsonLd data={JSON_LD} />
      <nav aria-label="Site" className="flex flex-wrap gap-x-5 gap-y-2 text-sm text-muted">
        <Link href="/" className={A}>
          &larr; Hindsight
        </Link>
        <Link href="/how-it-works" className={A}>
          How it works
        </Link>
        <Link href="/how-to-review-a-chess-game" className={A}>
          How to review a game
        </Link>
      </nav>
      <h1 className="mt-4 text-3xl font-extrabold tracking-[-0.03em]">Chess position analyzer</h1>
      <p className="mt-1 mb-4 max-w-[70ch] text-muted">Set up a board or paste a FEN, then play it out with Stockfish running in your browser.</p>
      {/* The analyzer renders only in the browser; reserving its height stops the text below from jumping. */}
      <div className="min-h-dvh">
        <Suspense>
          <PositionAnalyzer />
        </Suspense>
      </div>

      <section className={SECTION}>
        <h2 className={H2}>What you can do</h2>
        <ul className="mt-4 max-w-[60ch] list-disc space-y-2 pl-6 text-lg text-muted">
          <li>Set up any position from the piece palette, or clear the board and start from nothing. Drag a piece to move it, or off the board to remove it.</li>
          <li>Paste or copy a FEN.</li>
          <li>Run Stockfish 19 locally in your browser: evaluation, best-move arrow and best line.</li>
          <li>Play out your own moves or the engine&rsquo;s, with legal moves marked on the board, and see how each one is judged.</li>
          <li>Share the position on the board as a link, and reopen earlier ones from your history.</li>
        </ul>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>How to analyze a position or FEN</h2>
        <ol className="mt-4 max-w-[60ch] list-decimal space-y-2 pl-6 text-lg text-muted">
          <li>Place the pieces, or paste a FEN into the FEN box.</li>
          <li>Check the side to move and castling rights.</li>
          <li>
            Press <strong>Analyze</strong>.
          </li>
          <li>Read the evaluation and best line, then play moves to test your own ideas.</li>
        </ol>
      </section>

      <section className={SECTION}>
        <h2 className={H2}>Questions</h2>
        <div className="mt-8 grid max-w-[60ch] gap-6">
          {FAQ.map(({ q, a }) => (
            <div key={q}>
              <h3 className="text-xl font-bold">{q}</h3>
              <p className="mt-2 text-pretty text-muted">{a}</p>
            </div>
          ))}
        </div>
      </section>

      <section className={SECTION}>
        <p className={P}>
          Have a whole game?{" "}
          <Link href="/" className={A}>
            Review it move by move
          </Link>
          . More reading:{" "}
          <Link href="/how-it-works" className={A}>
            how it works
          </Link>
          ,{" "}
          <Link href="/how-to-review-a-chess-game" className={A}>
            how to review a game
          </Link>
          ,{" "}
          <Link href="/chess-move-classifications" className={A}>
            move classifications
          </Link>{" "}
          and{" "}
          <Link href="/brilliant-move" className={A}>
            brilliant moves
          </Link>
          .
        </p>
      </section>
    </main>
  );
}
