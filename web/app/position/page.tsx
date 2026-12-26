import Link from "next/link";
import { Suspense } from "react";
import { A } from "@/components/ArticleShell";
import { PositionAnalyzer } from "@/components/PositionAnalyzer";
import { pageMeta } from "@/lib/site";

export const metadata = pageMeta(
  "/position",
  "Chess position analyzer",
  "Set up a board or paste a FEN and analyze it with Stockfish in your browser. Free, no account: see the eval and best line, play it out and share the position.",
);

export default function Position() {
  return (
    <main className="mx-auto w-full max-w-[1240px] px-3 pt-5 pb-16 sm:px-5">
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
      <Suspense fallback={<div className="min-h-[70dvh]" />}>
        <PositionAnalyzer />
      </Suspense>
    </main>
  );
}
