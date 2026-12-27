"use client";

import { Chess } from "chess.js";
import { useEffect, useRef, useState } from "react";
import { mySide } from "@/lib/me";
import { analyzePositions, type PositionEval } from "@/lib/engine/pool";
import { canRetry, capturedPieces, decidingMoments, followUpLine, isGoodRetry, materialDiff, positionWhiteEval, sidelineBadge, uciToSan } from "@/lib/review";
import { playMove, primeSounds } from "@/lib/sfx";
import type { Badge, Report, Side, WhiteEval } from "@/lib/types";
import { Board } from "./Board";
import { EvalBar } from "./EvalBar";
import { EvalGraph } from "./EvalGraph";
import { Icon } from "./Icon";
import { MoveCard, type Mode } from "./MoveCard";
import { MoveList } from "./MoveList";
import { PlayerBar } from "./PlayerBar";
import { ReviewHeader } from "./ReviewHeader";
import { ReviewRecap } from "./ReviewRecap";
import { SummaryCard } from "./SummaryCard";

type Tab = "summary" | "moves";

const LINE_STEP_MS = 700;
const GAME: Mode = { kind: "game" };
const END: Mode = { kind: "end" };

type Props = {
  report: Report;
  startFen: string;
  /** Came from the shared cache (someone else's browser analyzed it), so offer a private re-check. */
  shared: boolean;
  /** Set when the review is stored and can be opened by link. */
  shareUrl?: string;
  /** Open at this ply on the Moves tab (share links to one moment, e.g. a player page's mistake example). */
  initialPly?: number;
  onReanalyze: () => void;
};

export function Review({ report, startFen, shared, shareUrl, initialPly, onReanalyze }: Props) {
  // Which side "you" played, from usernames remembered on this device (Review only renders client-side).
  const [me] = useState(() => mySide(report.headers));
  const site = (report.headers.Site ?? "").toLowerCase();
  const platform = site.includes("chess.com") ? "chesscom" : site.includes("lichess") ? "lichess" : null;
  const myName = me ? report.headers[me === "white" ? "White" : "Black"] : null;
  const [ply, setPly] = useState(() => Math.max(0, Math.min(report.moves.length, initialPly ?? 0)));
  const [flipped, setFlipped] = useState(me === "black");
  const [tab, setTab] = useState<Tab>(initialPly ? "moves" : "summary");
  const [mode, setMode] = useState<Mode>(GAME);
  const [picked, setPicked] = useState<string | null>(null);
  const [revealed, setRevealed] = useState(false);
  const [sound, setSound] = useState(() => {
    if (typeof window === "undefined") return false;
    try {
      return sessionStorage.getItem("sound") === "1";
    } catch {
      return false;
    }
  });
  const toggleSound = () => {
    if (!sound) primeSounds();
    const next = !sound;
    setSound(next);
    try {
      sessionStorage.setItem("sound", next ? "1" : "0");
    } catch {}
  };
  useEffect(() => {
    if (sound) primeSounds();
  }, [sound]);
  // Plies whose retry you solved: they stay revealed and the card says so.
  const [solved, setSolved] = useState<ReadonlySet<number>>(new Set());
  // Sideline engine results by FEN. No AbortSignal on these searches: aborting terminates the warm engine pool.
  const [evals, setEvals] = useState<ReadonlyMap<string, PositionEval>>(new Map());
  const [failedFens, setFailedFens] = useState<ReadonlySet<string>>(new Set());
  const asked = useRef(new Set<string>());
  const last = report.moves.length;
  const { moments, mine } = decidingMoments(report.moves, me);
  const momentPlies = moments.map((m) => m.ply);

  // On phones the board sits above the panel; after navigating from far down the page, bring it back into view.
  const boardRef = useRef<HTMLElement>(null);
  const showBoard = () => {
    const el = boardRef.current;
    if (el && el.getBoundingClientRect().top < 0) {
      el.scrollIntoView({ block: "start", behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" });
    }
  };
  // Any navigation leaves a follow-up line, retry or the end card and returns to the game.
  const go = (p: number) => {
    setMode(GAME);
    setPicked(null);
    setRevealed(false);
    setPly(Math.max(0, Math.min(last, p)));
    setTab("moves");
    showBoard();
  };
  // In a sideline the arrows walk its moves and leave it before its first; elsewhere they walk the game.
  const stepBy = (d: number) => {
    if (mode.kind !== "sideline") return go(ply + d);
    const index = mode.index + d;
    if (index < 0) return go(mode.from);
    setPicked(null);
    setMode({ ...mode, index: Math.min(index, mode.fens.length - 1) });
  };
  // Next/Previous walk the key moments only; after the last one the review ends on a recap.
  const nextMoment = mode.kind === "end" ? undefined : momentPlies.find((p) => p > ply);
  const prevMoment = mode.kind === "end" ? momentPlies.at(-1) : [...momentPlies].reverse().find((p) => p < ply);
  const canFinish = mode.kind !== "end" && nextMoment === undefined && moments.length > 0;
  const toNext = () => {
    if (nextMoment !== undefined) go(nextMoment);
    else if (canFinish) {
      setMode(END);
      setTab("moves");
      showBoard();
    }
  };
  const toPrev = () => prevMoment !== undefined && go(prevMoment);

  const onKeyRef = useRef<(e: KeyboardEvent) => void>(() => {});
  useEffect(() => {
    onKeyRef.current = (e: KeyboardEvent) => {
      const target = e.target instanceof HTMLElement ? e.target : null;
      if (target?.closest("input, textarea, select, [role=tablist]") || e.ctrlKey || e.metaKey || e.altKey) return;
      const step = { ArrowLeft: -1, ArrowRight: 1, Home: -Infinity, End: Infinity }[e.key];
      const key = e.key.toLowerCase();
      if (step !== undefined) {
        e.preventDefault();
        stepBy(step);
      } else if (key === "n") toNext();
      else if (key === "p") toPrev();
      else if (key === "f") setFlipped((f) => !f);
      else if (key === "s") toggleSound();
      else if (e.key === "Escape" && mode.kind !== "game") {
        setPicked(null);
        if (mode.kind === "line" || mode.kind === "retry") setRevealed(true);
        setMode(GAME);
      }
    };
  });

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => onKeyRef.current(e);
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  // Play the engine line out one move at a time, until the user steps it by hand.
  useEffect(() => {
    if (mode.kind !== "line" || !mode.playing || mode.index >= mode.fens.length - 1) return;
    const t = setTimeout(() => setMode({ ...mode, index: mode.index + 1 }), LINE_STEP_MS);
    return () => clearTimeout(t);
  }, [mode]);

  const move = ply ? report.moves[ply - 1] : null;
  const lastMoveRef = useRef(move);
  const fenBefore = ply > 1 ? report.moves[ply - 2].fen : startFen;
  const evalBefore = ply > 1 ? report.moves[ply - 2] : report.start;

  useEffect(() => {
    if (sound && move && mode.kind === "game" && lastMoveRef.current !== move) {
      playMove(move);
    }
    lastMoveRef.current = move;
  }, [sound, move, mode.kind]);

  useEffect(() => {
    if (sound && mode.kind === "line" && mode.index > 0) {
      const san = mode.sans[mode.index - 1];
      if (san) playMove({ san });
    }
  }, [sound, mode]);
  const fen = mode.kind === "line" || mode.kind === "sideline" ? mode.fens[mode.index] : mode.kind === "retry" ? mode.fen : (move?.fen ?? startFen);
  const { headers } = report;
  const names: Record<Side, string> = { white: headers.White || "White", black: headers.Black || "Black" };
  const ratings: Record<Side, string | undefined> = { white: headers.WhiteElo, black: headers.BlackElo };
  const material = materialDiff(fen);
  const captured = capturedPieces(fen);

  const isRevealed = revealed || solved.has(ply);
  const followUp = () => {
    if (!move) return;
    setRevealed(true);
    // After a best move, show what comes next from it; otherwise replay the better move from before it.
    const line = move.bestUci === move.uci ? followUpLine(move.fen, move.bestPv.slice(1)) : followUpLine(fenBefore, move.bestPv);
    setMode({ kind: "line", ...line, index: 0, playing: true });
  };
  const retry = () => {
    setPicked(null);
    setMode({ kind: "retry", fen: fenBefore, feedback: null });
  };
  const tryMove = (from: string, to: string): boolean => {
    if (!move || mode.kind !== "retry" || mode.feedback?.ok) return false;
    const chess = new Chess(mode.fen);
    let played;
    const bestUci = move.bestUci;
    const promotion = bestUci && bestUci.startsWith(from + to) && bestUci.length === 5 ? bestUci[4] : "q";
    try {
      played = chess.move({ from, to, promotion });
    } catch {
      return false; // illegal: the piece snaps back
    }
    const ok = isGoodRetry(move, played.lan);
    if (ok) setSolved((s) => new Set(s).add(ply));
    setMode({ kind: "retry", fen: ok ? chess.fen() : mode.fen, feedback: { ok, san: played.san, uci: played.lan } });
    if (sound) playMove({ san: played.san });
    return ok;
  };
  // Any legal move on the review board: the game's next move steps forward, anything else opens or extends a sideline.
  const playOnBoard = (from: string, to: string): boolean => {
    if (mode.kind !== "game" && mode.kind !== "sideline") return false;
    const chess = new Chess(fen);
    let played;
    try {
      played = chess.move({ from, to, promotion: "q" }); // shortcut: always queen, add a picker if asked
    } catch {
      return false;
    }
    setPicked(null);
    const gameNext = report.moves[mode.kind === "game" ? ply : mode.from]?.uci;
    if (played.lan === gameNext && (mode.kind === "game" || mode.index === 0)) {
      go((mode.kind === "game" ? ply : mode.from) + 1);
      return true;
    }
    if (mode.kind === "game") {
      setMode({ kind: "sideline", from: ply, fens: [fen, chess.fen()], sans: [played.san], ucis: [played.lan], index: 1 });
    } else if (mode.ucis[mode.index] === played.lan) {
      setMode({ ...mode, index: mode.index + 1 });
    } else {
      const i = mode.index;
      setMode({ ...mode, fens: [...mode.fens.slice(0, i + 1), chess.fen()], sans: [...mode.sans.slice(0, i), played.san], ucis: [...mode.ucis.slice(0, i), played.lan], index: i + 1 });
    }
    setTab("moves");
    if (sound) playMove({ san: played.san });
    return true;
  };
  // Tap-to-move for phones and keyboards: tap your piece, then its destination.
  const tapSquare = (square: string) => {
    if (mode.kind === "retry" ? mode.feedback?.ok : mode.kind !== "game" && mode.kind !== "sideline") return;
    const piece = new Chess(fen).get(square as Parameters<Chess["get"]>[0]);
    const mine = piece && piece.color === fen.split(" ")[1];
    if (picked && !mine) {
      setPicked(null);
      if (mode.kind === "retry") tryMove(picked, square);
      else playOnBoard(picked, square);
    } else setPicked(mine ? square : null);
  };

  // Check each new sideline position with a quick search; the pool queues them and late results stay cached.
  useEffect(() => {
    if (mode.kind !== "sideline") return;
    for (const f of mode.fens) {
      if (asked.current.has(f)) continue;
      asked.current.add(f);
      analyzePositions([f], { quality: "quick", multiPv: 1 })
        .then(([ev]) => setEvals((m) => new Map(m).set(f, ev)))
        .catch(() => setFailedFens((s) => new Set(s).add(f)));
    }
  }, [mode]);

  // The engine's take on the sideline move just played; null while it is still thinking.
  let verdict: { badge: Badge; best: string | null; bestUci: string | null; ev: WhiteEval } | null = null;
  let sidelineFailed = false;
  if (mode.kind === "sideline" && mode.index > 0) {
    const [prev, cur] = [mode.fens[mode.index - 1], mode.fens[mode.index]];
    const before = evals.get(prev);
    const after = evals.get(cur);
    sidelineFailed = failedFens.has(prev) || failedFens.has(cur);
    if (before && after) {
      const played = mode.ucis[mode.index - 1];
      const badge = sidelineBadge(before, after, played);
      // Don't give away an open retry: the first reply to its position says how good it was, not what to play.
      const open = mode.index === 1 && report.moves[mode.from] && canRetry(report.moves[mode.from]) && !solved.has(mode.from + 1);
      const bestUci = before.lines[0]?.uci;
      const showBest = badge !== "best" && !open && Boolean(bestUci) && bestUci !== played;
      verdict = {
        badge,
        best: showBest ? uciToSan(prev, bestUci!) : null,
        bestUci: showBest ? bestUci! : null,
        ev: positionWhiteEval(after),
      };
    }
  }

  // In game review, hide the best-move arrow on retryable errors until revealed or solved so the puzzle isn't spoiled.
  const onGame = mode.kind === "game" || mode.kind === "end";
  const hideBestArrow = Boolean(move && canRetry(move) && !isRevealed);
  const boardMove =
    onGame
      ? move && hideBestArrow
        ? { ...move, bestUci: null }
        : move
      : mode.kind === "retry" && mode.feedback?.ok
        ? { ply: 10_000 + ply, san: mode.feedback.san, uci: mode.feedback.uci, badge: "best" as const, bestUci: null }
        : mode.kind === "sideline" && verdict
          ? { ply: 20_000 + mode.index, san: mode.sans[mode.index - 1], uci: mode.ucis[mode.index - 1], badge: verdict.badge, bestUci: verdict.bestUci }
          : null;
  const interactive = mode.kind === "game" || mode.kind === "sideline" || mode.kind === "retry";
  const sidelineEv = mode.kind === "sideline" && evals.get(fen) ? positionWhiteEval(evals.get(fen)) : null;
  const [top, bottom]: Side[] = flipped ? ["white", "black"] : ["black", "white"];

  // Swipe the board to step through moves on phones.
  const touch = useRef<{ x: number; y: number } | null>(null);
  const onTouchEnd = (e: React.TouchEvent) => {
    const start = touch.current;
    touch.current = null;
    if (!start || mode.kind === "retry") return;
    const dx = e.changedTouches[0].clientX - start.x;
    const dy = e.changedTouches[0].clientY - start.y;
    if (Math.abs(dx) > 48 && Math.abs(dx) > 1.5 * Math.abs(dy)) stepBy(dx < 0 ? 1 : -1);
  };

  const start = () => go(moments[0]?.ply ?? 1);
  const startLabel = moments.length ? "Start with the first key moment" : "Start review";
  // Controls are 44px tall on phones (thumb targets) and compact on desktop.
  const startButton = "rounded-md bg-accent py-3 font-semibold text-[#141311] hover:brightness-110 lg:py-2.5";
  const navButton = "flex items-center justify-center gap-1.5 rounded bg-raised py-3 text-sm font-semibold hover:bg-line disabled:opacity-40 lg:py-2";
  // Two rows: walk the key moments on top, single-step and flip below.
  const navRows = (titles: boolean) => (
    <>
      <div className="grid grid-cols-2 gap-1">
        <button onClick={toPrev} disabled={prevMoment === undefined} className={navButton} title={titles ? "Previous key moment (P)" : undefined}>
          <Icon name="prev" size={18} />
          Previous key moment
        </button>
        <button onClick={toNext} disabled={nextMoment === undefined && !canFinish} className={navButton} title={titles ? (canFinish ? "Finish the review (N)" : "Next key moment (N)") : undefined}>
          {canFinish ? "Finish review" : "Next key moment"}
          <Icon name="next" size={18} />
        </button>
      </div>
      <div className="grid grid-cols-[1fr_1fr_auto_auto] gap-1">
        <button onClick={() => stepBy(-1)} aria-label="Previous move" title={titles ? "Previous move (←)" : undefined} className={navButton}>
          <Icon name="prev" />
        </button>
        <button onClick={() => stepBy(1)} aria-label="Next move" title={titles ? "Next move (→)" : undefined} className={navButton}>
          <Icon name="next" />
        </button>
        <button onClick={() => setFlipped((f) => !f)} aria-label="Flip board" title={titles ? "Flip board (F)" : undefined} className={`${navButton} px-3`}>
          <Icon name="flip" />
        </button>
        <button
          onClick={toggleSound}
          aria-label={sound ? "Sound on" : "Sound off"}
          aria-pressed={sound}
          title={titles ? (sound ? "Sound on (S)" : "Sound off (S)") : undefined}
          className={`${navButton} px-3 aria-pressed:text-accent`}
        >
          <Icon name={sound ? "soundOn" : "soundOff"} size={18} />
        </button>
      </div>
    </>
  );

  return (
    <main className="mx-auto grid w-full max-w-[1240px] grid-cols-[minmax(0,1fr)] gap-4 p-3 pb-32 sm:p-5 sm:pb-32 lg:h-dvh lg:grid-cols-[minmax(0,1fr)_minmax(320px,380px)] lg:gap-5 lg:pb-5">
      <section
        ref={boardRef}
        className="mx-auto scroll-mt-3 flex w-full max-w-[calc(100dvh-6rem)] flex-col gap-1.5 lg:self-center"
        aria-label="Board"
        // Dragging a piece must not also swipe through the game.
        onTouchStart={(e) => (touch.current = (e.target as Element).closest("[data-piece]") ? null : { x: e.touches[0].clientX, y: e.touches[0].clientY })}
        onTouchEnd={onTouchEnd}
      >
        <PlayerBar side={top} name={me === top ? `${names[top]} (you)` : names[top]} rating={ratings[top]} material={material} captured={captured[top]} />
        <div className="flex gap-2">
          {/* During a retry or an engine line the bar shows the position being explored, not the played move. */}
          <EvalBar ev={sidelineEv ?? (onGame || mode.kind === "sideline" ? (move ?? report.start) : evalBefore)} flipped={flipped} />
          <div className="min-w-0 flex-1 shadow-[0_6px_24px_rgba(0,0,0,0.35)]">
            <Board
              fen={fen}
              flipped={flipped}
              move={boardMove}
              onMove={mode.kind === "retry" ? tryMove : interactive ? playOnBoard : undefined}
              onSquareClick={interactive ? tapSquare : undefined}
              dimmed={mode.kind === "sideline"}
              // In a retry, mark the opponent's move you're answering.
              lastUci={
                mode.kind === "retry" && !mode.feedback?.ok && ply > 1
                  ? report.moves[ply - 2].uci
                  : mode.kind === "sideline" && mode.index > 0 && !verdict
                    ? mode.ucis[mode.index - 1]
                    : undefined
              }
              selected={interactive ? picked : null}
              fx={{ intensity: "subtle", prevFen: mode.kind === "sideline" ? mode.fens[Math.max(0, mode.index - 1)] : fenBefore }}
            />
          </div>
        </div>
        <PlayerBar side={bottom} name={me === bottom ? `${names[bottom]} (you)` : names[bottom]} rating={ratings[bottom]} material={material} captured={captured[bottom]} />
      </section>

      {/* On phones the order is: what you need while stepping (tabs, card, list), then the graph and the game header. */}
      <aside className="flex min-w-0 flex-col gap-4 rounded-lg bg-surface p-4 lg:my-5 lg:min-h-0">
        <ReviewHeader
          report={report}
          names={names}
          me={me}
          myName={myName}
          platform={platform}
          shared={shared}
          shareUrl={shareUrl}
          fen={fen}
          sound={sound}
          onToggleSound={toggleSound}
          onReanalyze={onReanalyze}
        />

        <div className="order-3 lg:order-none">
          <EvalGraph report={report} ply={ply} onSelect={go} />
        </div>

        <div
          role="tablist"
          aria-label="Review views"
          className="order-1 grid grid-cols-2 gap-1 rounded-md bg-bg p-1 text-sm font-semibold lg:order-none"
          onKeyDown={(e) => {
            if (e.key === "ArrowLeft" || e.key === "ArrowRight") {
              e.preventDefault();
              const next = tab === "summary" ? "moves" : "summary";
              setTab(next);
              document.getElementById(`tab-${next}`)?.focus();
            }
          }}
        >
          {(["summary", "moves"] as const).map((t) => (
            <button
              key={t}
              role="tab"
              id={`tab-${t}`}
              aria-selected={tab === t}
              aria-controls={`panel-${t}`}
              tabIndex={tab === t ? 0 : -1}
              onClick={() => setTab(t)}
              className="rounded px-3 py-3 text-muted hover:text-fg aria-selected:bg-raised aria-selected:text-fg lg:py-1.5"
            >
              {t === "summary" ? "Summary" : "Moves"}
            </button>
          ))}
        </div>

        <div role="tabpanel" id={`panel-${tab}`} aria-labelledby={`tab-${tab}`} className="order-2 flex min-h-0 flex-1 flex-col gap-3 lg:order-none">
          {tab === "summary" ? (
            <>
              <SummaryCard report={report} names={names} me={me} moments={moments} mine={mine} solved={solved} onJump={go} />
              {/* Phones get this in the sticky bar instead, within thumb reach. */}
              <button onClick={start} className={`${startButton} hidden lg:block`}>
                {startLabel}
              </button>
            </>
          ) : mode.kind === "end" ? (
            <ReviewRecap
              report={report}
              names={names}
              me={me}
              myName={myName}
              moments={moments}
              onJump={go}
              onSummary={() => {
                setMode(GAME);
                setTab("summary");
              }}
              onStep={() => go(ply + 1)}
            />
          ) : (
            <>
              <MoveCard
                move={move}
                fenBefore={fenBefore}
                opening={report.opening}
                mode={mode}
                revealed={isRevealed}
                solved={solved.has(ply)}
                you={myName}
                moment={momentPlies.includes(ply) ? { index: momentPlies.indexOf(ply) + 1, total: momentPlies.length } : null}
                onReveal={() => setRevealed(true)}
                onFollowUp={followUp}
                onRetry={retry}
                verdict={verdict}
                failed={sidelineFailed}
                onExit={() => {
                  setPicked(null);
                  if (mode.kind !== "sideline") setRevealed(true);
                  setMode(GAME);
                }}
                onLineStep={(index) =>
                  mode.kind === "line"
                    ? setMode({ ...mode, index, playing: index === 0 })
                    : mode.kind === "sideline" && (setPicked(null), setMode({ ...mode, index: Math.min(index, mode.fens.length - 1) }))
                }
              />
              <MoveList moves={report.moves} ply={ply} onSelect={go} />
            </>
          )}
        </div>

        {/* Desktop navigation; phones get the sticky bar below instead. */}
        {/* Hidden on Summary and End recap to give the key moments the height; both have their own action buttons. */}
        <nav aria-label="Move navigation" className={`order-5 hidden gap-1 lg:order-none ${tab === "moves" && mode.kind !== "end" ? "lg:grid" : ""}`}>
          {navRows(true)}
          <p className="pt-1 text-center text-xs text-muted">
            <kbd>←</kbd> <kbd>→</kbd> step · <kbd>N</kbd> <kbd>P</kbd> key moments · <kbd>F</kbd> flip · <kbd>S</kbd> sound · <kbd>Esc</kbd> back to the game
          </p>
        </nav>
      </aside>

      <nav
        aria-label="Move navigation"
        className="fixed inset-x-0 bottom-0 z-50 grid gap-1 border-t border-line bg-surface/95 p-2 pb-[max(0.5rem,env(safe-area-inset-bottom))] lg:hidden"
      >
        {tab === "summary" ? (
          <button onClick={start} className={startButton}>
            {startLabel}
          </button>
        ) : mode.kind === "end" ? (
          <button
            onClick={() => {
              setMode(GAME);
              setTab("summary");
            }}
            className={startButton}
          >
            Back to summary
          </button>
        ) : (
          navRows(false)
        )}
      </nav>
    </main>
  );
}
