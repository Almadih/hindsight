import Link from "next/link";
import { BADGE } from "@/lib/review";
import type { Badge } from "@/lib/types";
import { BadgeIcon } from "../BadgeIcon";

// Ordered best to worst along one scale: how much of your winning chances the move gives away.
// The rule text lives in BADGE (lib/review.ts) so the review page shows the same words.
const SCALE: { badge: Badge; lost: string }[] = [
  { badge: "brilliant", lost: "0%" },
  { badge: "great", lost: "0%" },
  { badge: "best", lost: "0%" },
  { badge: "excellent", lost: "under 3%" },
  { badge: "good", lost: "3–5%" },
  { badge: "inaccuracy", lost: "5–10%" },
  { badge: "mistake", lost: "10–28%" },
  { badge: "miss", lost: "10%+" },
  { badge: "blunder", lost: "28%+" },
];

// Verdicts with their own guide page; linking them from the homepage body helps those pages rank.
const GUIDE: Partial<Record<Badge, string>> = {
  brilliant: "/brilliant-move",
  great: "/great-move",
  inaccuracy: "/blunder-mistake-inaccuracy",
  mistake: "/blunder-mistake-inaccuracy",
  miss: "/miss-in-chess",
  blunder: "/blunder-mistake-inaccuracy",
};

/** Every verdict as one ladder, from keeping all your chances to throwing them away; Book sits off the scale. */
export function VerdictLadder() {
  return (
    <div>
      <div className="mb-3 grid grid-cols-[2.5rem_1fr_auto] gap-4 text-sm text-muted">
        <span />
        <span>Verdict</span>
        <span className="text-right">Winning chances lost</span>
      </div>
      <ol className="relative">
        {/* The scale itself: green where you keep your chances, red where you throw them away. */}
        <span aria-hidden="true" className="absolute top-5 bottom-5 left-[1.2rem] w-0.5 bg-linear-to-b from-[#26c2a3] via-[#f7c631] to-[#fa412d]" />
        {SCALE.map(({ badge, lost }) => (
          <li key={badge} className="relative grid grid-cols-[2.5rem_1fr_auto] items-center gap-4 py-3">
            <BadgeIcon badge={badge} size={40} className="relative" />
            <div className="min-w-0">
              <p className="text-lg font-bold" style={{ color: BADGE[badge].color }}>
                {GUIDE[badge] ? (
                  <Link href={GUIDE[badge]} className="underline decoration-current/30 underline-offset-4 hover:decoration-current">
                    {BADGE[badge].label}
                  </Link>
                ) : (
                  BADGE[badge].label
                )}
              </p>
              <p className="text-pretty text-muted">{BADGE[badge].rule}</p>
            </div>
            <span className="text-right text-lg font-bold tabular-nums">{lost}</span>
          </li>
        ))}
      </ol>
      <p className="mt-4 flex items-center gap-4 border-t border-line pt-4">
        <BadgeIcon badge="book" size={40} className="shrink-0" />
        <span className="text-pretty text-muted">
          <span className="font-bold" style={{ color: BADGE.book.color }}>
            Book
          </span>{" "}
          sits off the scale: known opening theory, not judged.
        </span>
      </p>
    </div>
  );
}
