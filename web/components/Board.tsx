"use client";

import { useEffect, useRef } from "react";
import { Chessboard, defaultArrowOptions } from "react-chessboard";
import { PIECES } from "@/lib/pieces";
import { BADGE } from "@/lib/review";
import type { Badge, ReviewMove } from "@/lib/types";
import { BadgeIcon } from "./BadgeIcon";
import { MoveFX, type FxIntensity } from "./MoveFX";

const LIGHT = { backgroundColor: "#ebecd0" };
const DARK = { backgroundColor: "#739552" };
// Greyed squares mark a sideline; colours only, so badges and move tints stay bright.
const LIGHT_DIM = { backgroundColor: "#d6d6cc" };
const DARK_DIM = { backgroundColor: "#8b957f" };
const BEST_ARROW = "#81b64c";
const ARROWS = { ...defaultArrowOptions, arrowWidthDenominator: 3.6, opacity: 0.92 };
const SHAKE: Partial<Record<Badge, number>> = { blunder: 1, miss: 0.7, mistake: 0.55 };
const QUIET = new Set<Badge>(["best", "excellent", "good", "book"]);

type Props = {
  fen: string;
  flipped: boolean;
  /** The move that led to `fen`, decorated with its badge; null for the start position and for variations. */
  move: Pick<ReviewMove, "ply" | "san" | "uci" | "badge" | "bestUci"> | null;
  /** Retry mode: return true to accept the dropped move. */
  onMove?: (from: string, to: string) => boolean;
  /** Move effects; `prevFen` is the position before `move`. */
  fx?: { intensity: FxIntensity; prevFen: string };
  /** Unique per page when several boards are shown. */
  id?: string;
  /** An engine suggestion to draw when there is no reviewed move (the live analysis screen). */
  hintUci?: string;
  /** Tap-to-move (retry): squares report taps, and the picked square is highlighted. */
  onSquareClick?: (square: string) => void;
  selected?: string | null;
  /** A move to mark neutrally (retry: the opponent's move you're answering). */
  lastUci?: string;
  /** Sideline: grey squares show we've left the game. */
  dimmed?: boolean;
};

// Neutral, so it never reads as a verdict colour.
const LAST_MOVE = { boxShadow: "inset 0 0 0 3px rgb(20 19 17 / 0.4)", backgroundColor: "rgb(20 19 17 / 0.14)" };

/** Board at one ply: the played move tinted by its badge, badge on the target square, best move as an arrow. */
export function Board({ fen, flipped, move, onMove, fx, id = "review-board", hintUci, onSquareClick, selected, lastUci, dimmed }: Props) {
  const wrap = useRef<HTMLDivElement>(null);
  const from = move?.uci.slice(0, 2);
  const to = move?.uci.slice(2, 4);
  const tint = move && { backgroundColor: `color-mix(in srgb, ${BADGE[move.badge].color} 50%, transparent)` };
  const showBest = move?.bestUci && move.bestUci !== move.uci && move.badge !== "book" && move.badge !== "best";
  const epic = fx?.intensity === "epic";
  // On the landing replay, key verdicts land oversized and break out of their square.
  const big = epic && move && !QUIET.has(move.badge);
  // The badge overhangs its square's top-right corner, which the board clips on its own top row and right
  // column; there it tucks inside the corner instead. Edges are visual, so flipping is accounted for.
  const onTop = to ? to[1] === (flipped ? "1" : "8") : false;
  const onRight = to ? to[0] === (flipped ? "a" : "h") : false;
  const badgeBox = [
    onTop ? "top-[2%]" : big ? "-top-[34%]" : "-top-[14%]",
    onRight ? "right-[2%]" : big ? "-right-[34%]" : "-right-[14%]",
    big && !(onTop || onRight) ? "w-[68%]" : big ? "w-[54%]" : "w-[44%]",
  ].join(" ");

  // Bad verdicts shake the board. WAAPI, so the board itself never remounts mid-animation.
  const shake = epic && move && SHAKE[move.badge] ? `${move.ply}:${SHAKE[move.badge]}` : null;
  useEffect(() => {
    if (!shake || !wrap.current || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    const s = Number(shake.split(":")[1]);
    wrap.current.animate(
      [0, -12, 10, -8, 6, -3, 0].map((x, i) => ({ transform: `translateX(${x * s}px) rotate(${i % 6 ? (i % 2 ? 0.6 : -0.6) * s : 0}deg)` })),
      { duration: 460, easing: "cubic-bezier(0.3, 0.7, 0.4, 1)" },
    );
  }, [shake]);

  // The board library makes every piece a tab stop. Off-retry nothing on it is interactive, so the board is one
  // labelled image instead of 32 unnamed buttons.
  const interactive = Boolean(onMove || onSquareClick);
  return (
    <div
      ref={wrap}
      className="relative"
      role={interactive ? undefined : "img"}
      aria-label={interactive ? undefined : move ? `Board after ${move.san} (${BADGE[move.badge].label})` : "Chess board"}
    >
      {/* inert also hides a node's own label, so it goes on this inner wrapper, not the labelled one. */}
      <div inert={!interactive}>
        <Chessboard
          options={{
            id,
            pieces: PIECES,
            position: fen,
            boardOrientation: flipped ? "black" : "white",
            allowDragging: Boolean(onMove),
            canDragPiece: ({ piece }) => piece.pieceType[0] === fen.split(" ")[1],
            onPieceDrop: ({ sourceSquare, targetSquare }) => Boolean(onMove && targetSquare && onMove(sourceSquare, targetSquare)),
            onSquareClick: onSquareClick ? ({ square }) => onSquareClick(square) : undefined,
            animationDurationInMs: epic ? 260 : 180,
            lightSquareStyle: dimmed ? LIGHT_DIM : LIGHT,
            darkSquareStyle: dimmed ? DARK_DIM : DARK,
            arrowOptions: ARROWS,
            arrows: showBest
              ? [{ startSquare: move.bestUci!.slice(0, 2), endSquare: move.bestUci!.slice(2, 4), color: BEST_ARROW }]
              : !move && hintUci
                ? [{ startSquare: hintUci.slice(0, 2), endSquare: hintUci.slice(2, 4), color: BEST_ARROW }]
                : [],
            // A custom squareRenderer replaces the wrapper that would apply `squareStyles`, so tint here instead.
            squareRenderer: ({ square, children }) => (
              <div
                className="relative size-full"
                style={
                  square === selected
                    ? { boxShadow: "inset 0 0 0 4px rgb(129 182 76 / 0.95)", backgroundColor: "rgb(129 182 76 / 0.25)" }
                    : tint && (square === from || square === to)
                      ? tint
                      : lastUci && (square === lastUci.slice(0, 2) || square === lastUci.slice(2, 4))
                        ? LAST_MOVE
                        : undefined
                }
              >
                {children}
                {move && square === to && (
                  <BadgeIcon
                    key={move.ply}
                    badge={move.badge}
                    size={40}
                    className={`${epic ? "badge-slam" : "badge-pop"} pointer-events-none absolute z-30 h-auto min-w-5 ${badgeBox}`}
                  />
                )}
              </div>
            ),
          }}
        />
      </div>
      {fx && move && <MoveFX key={move.ply} move={move} prevFen={fx.prevFen} fen={fen} flipped={flipped} intensity={fx.intensity} />}
    </div>
  );
}
