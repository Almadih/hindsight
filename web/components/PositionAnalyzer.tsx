"use client";

import { Chess, type Square } from "chess.js";
import { useSearchParams } from "next/navigation";
import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from "react";
import { Board } from "@/components/Board";
import { EvalBar } from "@/components/EvalBar";
import { Icon } from "@/components/Icon";
import { MiniBoard } from "@/components/MiniBoard";
import { analyzePositions, QUALITY_DEPTH, readQuality, type AnalysisQuality, type PositionEval } from "@/lib/engine/pool";
import { pieceSrc } from "@/lib/pieces";
import {
  deletePosition,
  formatPositionDate,
  loadPositions,
  readRaw,
  replayLine,
  restorePosition,
  savePosition,
  searchPositions,
  stateLabel,
  subscribePositions,
  type SavedPosition,
} from "@/lib/position-history";
import {
  editSetup,
  EMPTY_SETUP,
  homeCastling,
  numberedMoves,
  outcome,
  pieceMap,
  placementOf,
  positionFen,
  readSetup,
  setupFen,
  START_SETUP,
  type Setup,
} from "@/lib/position-setup";
import { BADGE, followUpLine, formatEval, positionWhiteEval, sidelineBadge, uciToSan } from "@/lib/review";

const noSubscribe = () => () => {};

export function PositionAnalyzer() {
  const fen = useSearchParams().get("fen");
  // localStorage is read while rendering, so nothing renders until we're in the browser.
  const inBrowser = useSyncExternalStore(noSubscribe, () => true, () => false);
  return inBrowser ? <Analyzer key={fen} urlFen={fen} /> : null;
}

type Line = { fens: string[]; sans: string[]; ucis: string[]; idx: number };
const newLine = (fen: string, moves: string[] = []): Line => ({ ...replayLine(fen, moves), idx: moves.length });

const BUTTON = "flex min-h-11 items-center justify-center gap-1.5 rounded bg-raised px-3 py-2 text-sm font-semibold hover:bg-line disabled:opacity-40";
const PRIMARY = "min-h-11 rounded-md bg-accent px-4 py-3 font-bold text-[#141311] hover:brightness-110 disabled:opacity-40";
const FIELD = "w-full rounded-md border border-line bg-bg px-3 py-2 text-sm";

const ROLES = { k: "king", q: "queen", r: "rook", b: "bishop", n: "knight", p: "pawn" } as const;
const pieceName = (p: string) => `${p === p.toUpperCase() ? "White" : "Black"} ${ROLES[p.toLowerCase() as keyof typeof ROLES]}`;

const setupFromFen = (f: string): Setup | null => {
  const parsed = readSetup(f);
  if (parsed) return parsed;
  const parts = f.split(" ");
  if (parts.length >= 6) {
    parts[4] = String(Math.min(9999, Math.max(0, Number(parts[4]) || 0)));
    parts[5] = String(Math.min(9999, Math.max(1, Number(parts[5]) || 1)));
    return readSetup(parts.join(" "));
  }
  return null;
};

function Analyzer({ urlFen }: { urlFen: string | null }) {
  const [fromUrl] = useState(() => (urlFen === null ? null : positionFen(urlFen)));
  const [line, setLine] = useState<Line | null>(() => (fromUrl?.fen ? newLine(fromUrl.fen) : null)); // null = setting up
  const [setup, setSetup] = useState<Setup>(() => (urlFen && readSetup(urlFen)) || START_SETUP);
  const [text, setText] = useState(() => urlFen ?? setupFen(START_SETUP));
  const [pick, setPick] = useState<string | null>("P"); // null is the eraser
  const [flipped, setFlipped] = useState(() => fromUrl?.fen?.split(" ")[1] === "b");
  const [quality, setQuality] = useState<AnalysisQuality>(readQuality);
  const [showBest, setShowBest] = useState(true);
  const [selected, setSelected] = useState<string | null>(null);
  const [promotion, setPromotion] = useState<{ from: string; to: string } | null>(null);
  const [status, setStatus] = useState("");
  // Engine results and failures, keyed by quality and FEN.
  const [evals, setEvals] = useState(() => new Map<string, PositionEval>());
  const cache = useRef(new Map<string, PositionEval>());
  const [failed, setFailed] = useState(() => new Set<string>());
  const [attempt, setAttempt] = useState(0); // bumped by Retry to search again
  /** The moves this session saved last, so that history entry is updated rather than duplicated. */
  const saved = useRef<string[] | null>(null);
  const field = useRef<HTMLInputElement>(null);
  const dialog = useRef<HTMLDialogElement>(null);

  const fen = line ? line.fens[line.idx] : null;
  const parent = line && line.idx > 0 ? line.fens[line.idx - 1] : null;
  const over = fen ? outcome(fen) : null;

  useEffect(() => {
    if (fromUrl?.fen) saved.current = savePosition(fromUrl.fen, []);
  }, [fromUrl]);

  // Search the position on the board and its parent; leaving either aborts.
  useEffect(() => {
    // Parent first: the pool derives a forced move's score from the position after it.
    const wanted = [parent, fen].filter((f): f is string => Boolean(f) && !outcome(f!) && !cache.current.has(`${quality}|${f}`));
    if (!wanted.length) return;
    const ctrl = new AbortController();
    // Positions that already have a result haven't failed.
    const fail = (fens: string[]) => setFailed((s) => new Set([...s, ...fens.map((f) => `${quality}|${f}`).filter((k) => !cache.current.has(k))]));
    analyzePositions(wanted, {
      quality,
      multiPv: 1,
      signal: ctrl.signal,
      onPosition: (i, ev) => {
        if (!ev.lines.length) return fail([wanted[i]]);
        cache.current.set(`${quality}|${wanted[i]}`, ev);
        setEvals(new Map(cache.current));
      },
    }).catch(() => {
      if (!ctrl.signal.aborted) fail(wanted);
    });
    return () => ctrl.abort();
  }, [parent, fen, quality, attempt]);

  useEffect(() => {
    if (promotion) dialog.current?.showModal();
  }, [promotion]);

  // Finished positions need no engine.
  const evalOf = (f: string | null) => (f === null ? undefined : outcome(f) ? { fen: f, lines: [] } : evals.get(`${quality}|${f}`));
  const ev = evalOf(fen);
  const before = evalOf(parent);
  const best = over ? undefined : ev?.lines[0];
  const lost = (f: string | null) => f !== null && !evalOf(f) && failed.has(`${quality}|${f}`);
  const engineFailed = lost(fen);
  const verdictFailed = engineFailed || lost(parent);

  const goTo = (i: number) => {
    if (!line) return;
    const next = Math.max(0, Math.min(i, line.sans.length));
    if (next === line.idx) return;
    setLine({ ...line, idx: next });
    setSelected(null);
    setFailed(new Set()); // coming back to a failed position retries it
  };

  const open = (start: string, moves: string[] = []) => {
    const next = newLine(start, moves);
    saved.current = savePosition(start, next.ucis, moves.length ? next.ucis : null);
    const samePos =
      line !== null &&
      line.fens[0] === next.fens[0] &&
      line.idx === next.idx &&
      line.ucis.length === next.ucis.length &&
      line.ucis.every((u, i) => u === next.ucis[i]);
    if (samePos) {
      setSelected(null);
      setStatus("");
      window.scrollTo({ top: 0 });
      return;
    }
    setLine(next);
    setFlipped(start.split(" ")[1] === "b");
    setSelected(null);
    setFailed(new Set());
    setStatus("");
    window.scrollTo({ top: 0 });
  };

  const play = (from: string, to: string, promoteTo?: string): boolean => {
    if (!line || !fen || over) return false;
    const chess = new Chess(fen);
    const legal = chess.moves({ verbose: true }).filter((m) => m.from === from && m.to === to);
    if (!legal.length) return false;
    if (legal[0].promotion && !promoteTo) {
      setPromotion({ from, to });
      return false;
    }
    const move = chess.move({ from, to, promotion: promoteTo });
    setSelected(null);
    setFailed(new Set());
    // The same move as before steps forward; a different one replaces the rest of the line.
    if (line.ucis[line.idx] === move.lan) {
      goTo(line.idx + 1);
      return true;
    }
    const ucis = [...line.ucis.slice(0, line.idx), move.lan];
    setLine({ fens: [...line.fens.slice(0, line.idx + 1), chess.fen()], sans: [...line.sans.slice(0, line.idx), move.san], ucis, idx: line.idx + 1 });
    saved.current = savePosition(line.fens[0], ucis, saved.current);
    return true;
  };

  const tapSquare = (square: string) => {
    if (!fen) return;
    const chess = new Chess(fen);
    const mine = chess.get(square as Square)?.color === chess.turn();
    if (selected && !mine) {
      setSelected(null);
      play(selected, square);
    } else setSelected(mine && square !== selected ? square : null);
  };

  const onKey = (e: KeyboardEvent) => {
    if (!line || promotion || e.altKey || e.ctrlKey || e.metaKey || (e.target as Element).closest("input, select, textarea")) return;
    const to = { ArrowLeft: line.idx - 1, ArrowRight: line.idx + 1, Home: 0, End: line.sans.length }[e.key];
    if (to !== undefined) {
      e.preventDefault();
      goTo(to);
    } else if (e.key === "f") setFlipped((f) => !f);
  };
  const onKeyRef = useRef(onKey);
  useEffect(() => {
    onKeyRef.current = onKey;
  });
  useEffect(() => {
    const listener = (e: KeyboardEvent) => onKeyRef.current(e);
    window.addEventListener("keydown", listener);
    return () => window.removeEventListener("keydown", listener);
  }, []);

  const show = (next: Setup) => {
    setSetup(next);
    setText(setupFen(next));
    setStatus("");
  };
  // Unreadable text leaves the board as it was.
  const typeFen = (value: string) => {
    setText(value);
    setSetup((s) => readSetup(value) ?? s);
    setStatus("");
  };
  const tapSetup = (square: string) => {
    const map = pieceMap(setup.placement);
    if (pick === null || map.get(square) === pick) map.delete(square);
    else map.set(square, pick);
    show(editSetup(setup, { placement: placementOf(map) }));
  };
  const moveSetup = (from: string, to: string): boolean => {
    if (from === to) return false;
    const map = pieceMap(setup.placement);
    const piece = map.get(from);
    if (!piece) return false;
    map.delete(from);
    map.set(to, piece);
    show(editSetup(setup, { placement: placementOf(map) }));
    return true;
  };
  const dropOffSetup = (from: string) => {
    const map = pieceMap(setup.placement);
    if (!map.delete(from)) return;
    show(editSetup(setup, { placement: placementOf(map) }));
  };
  const paste = async () => {
    try {
      const value = await navigator.clipboard.readText();
      if (value.trim()) typeFen(value.trim());
      else setStatus("Nothing to paste. Copy a FEN first.");
    } catch {
      field.current?.focus();
      setStatus("Your browser blocked pasting. Paste into the FEN box instead.");
    }
  };
  const copy = async (value: string, done: string) => {
    try {
      await navigator.clipboard.writeText(value);
      setStatus(done);
    } catch {
      setStatus(`Couldn’t copy. ${value}`);
    }
  };

  const historyRaw = useSyncExternalStore(subscribePositions, readRaw, () => "");
  const history = useMemo(() => loadPositions(historyRaw), [historyRaw]);

  const check = positionFen(text);
  const lastSan = line && line.idx > 0 ? line.sans[line.idx - 1] : null;
  const lastUci = line && line.idx > 0 ? line.ucis[line.idx - 1] : undefined;
  const badge = before && ev && lastUci ? sidelineBadge(before, ev, lastUci) : null;
  const beforeBest = before?.lines[0]?.uci;
  const better = badge && badge !== "best" && parent && beforeBest && beforeBest !== lastUci ? uciToSan(parent, beforeBest) : null;
  const known = ev ?? before;
  const pv = fen && best ? followUpLine(fen, best.pv) : null;

  const castles = homeCastling(setup.placement);
  const tray = (pieces: string) => (
    <div className="grid grid-cols-6 gap-1 rounded-lg bg-[#716d68] p-1">
      {[...pieces].map((p) => (
        <button
          key={p}
          onClick={() => setPick(p)}
          aria-pressed={pick === p}
          aria-label={pieceName(p)}
          className="flex h-11 items-center justify-center rounded-md border-2 border-transparent aria-pressed:border-[#141311] aria-pressed:bg-fg"
        >
          {/* eslint-disable-next-line @next/next/no-img-element -- static SVGs in a static export */}
          <img src={pieceSrc(p)} alt="" width={36} height={36} />
        </button>
      ))}
    </div>
  );

  return (
    <div className={`${line ? "" : "pb-28 lg:pb-0"} grid grid-cols-[minmax(0,1fr)] gap-4 lg:grid-cols-[minmax(0,1fr)_minmax(320px,400px)] lg:items-start lg:gap-6`}>
      <section aria-label="Board" className="mx-auto flex w-full max-w-[max(280px,min(100%,calc(100dvh-11rem)))] flex-col gap-2">
        {line ? (
          <div className="flex gap-2">
            <EvalBar ev={known ? positionWhiteEval(known) : { evalWhite: 0, mateWhite: null }} flipped={flipped} />
            <div className="min-w-0 flex-1">
              <Board
                id="position-board"
                fen={fen!}
                flipped={flipped}
                move={badge && lastUci ? { ply: line.idx, san: lastSan!, uci: lastUci, badge, bestUci: null } : null}
                lastUci={lastUci}
                hintUci={showBest ? best?.uci : undefined}
                onMove={play}
                onSquareClick={tapSquare}
                selected={selected}
              />
            </div>
          </div>
        ) : (
          <>
            {tray(flipped ? "KQRBNP" : "kqrbnp")}
            <Board
              id="position-board"
              fen={setupFen({ ...setup, castling: "", ep: "-" })}
              flipped={flipped}
              move={null}
              onSquareClick={tapSetup}
              freeDrag
              onMove={moveSetup}
              onDropOffBoard={dropOffSetup}
            />
            {tray(flipped ? "kqrbnp" : "KQRBNP")}
          </>
        )}
      </section>

      <div className="flex min-w-0 flex-col gap-3 rounded-lg bg-surface p-4">
        {line ? (
          <>
            <div role="status" className="min-h-16 text-sm">
              {lastSan && (
                <p className="text-base font-bold">
                  {badge ? `${lastSan} ${BADGE[badge].phrase}` : verdictFailed ? `${lastSan}: engine unavailable` : `Judging ${lastSan}…`}
                </p>
              )}
              {better && <p className="text-muted">Best was {better}.</p>}
              <p className="text-muted">{over ?? `${fen!.split(" ")[1] === "w" ? "White" : "Black"} to move.`}</p>
            </div>
            {verdictFailed && (
              <button
                onClick={() => {
                  setFailed(new Set());
                  setAttempt((n) => n + 1);
                }}
                className={BUTTON}
              >
                Retry engine
              </button>
            )}
            {!over && (
              <div className="flex min-h-11 items-center gap-2 rounded-md bg-bg px-3 py-2 text-sm">
                {engineFailed ? (
                  <span className="text-danger">Engine unavailable.</span>
                ) : !showBest ? (
                  <span className="text-muted">Best line hidden</span>
                ) : !pv ? (
                  <span className="text-muted">Thinking…</span>
                ) : (
                  <>
                    <span className="font-extrabold tabular-nums">{formatEval(positionWhiteEval(ev))}</span>
                    <span className="min-w-0 font-semibold tabular-nums">{numberedMoves(fen!, pv.sans).join(" ")}</span>
                  </>
                )}
              </div>
            )}
            <div className="grid grid-cols-[auto_1fr] gap-1">
              <button onClick={() => setShowBest((v) => !v)} className={BUTTON}>
                {showBest ? "Hide best" : "Show best"}
              </button>
              <button onClick={() => best && play(best.uci.slice(0, 2), best.uci.slice(2, 4), best.uci[4])} disabled={!best} className={PRIMARY}>
                Play best
              </button>
            </div>
            <div className="grid grid-cols-5 gap-1">
              <button onClick={() => goTo(0)} disabled={line.idx === 0} className={BUTTON}>
                Start
              </button>
              <button onClick={() => goTo(line.idx - 1)} disabled={line.idx === 0} aria-label="Back" className={BUTTON}>
                <Icon name="prev" />
              </button>
              <button onClick={() => goTo(line.idx + 1)} disabled={line.idx === line.sans.length} aria-label="Forward" className={BUTTON}>
                <Icon name="next" />
              </button>
              <button onClick={() => goTo(line.sans.length)} disabled={line.idx === line.sans.length} className={BUTTON}>
                End
              </button>
              <button onClick={() => setFlipped((f) => !f)} aria-label="Flip board" className={BUTTON}>
                <Icon name="flip" />
              </button>
            </div>
            <ol aria-label="Moves" className="flex max-h-32 flex-wrap gap-1 overflow-y-auto text-sm tabular-nums">
              {numberedMoves(line.fens[0], line.sans).map((san, i) => (
                <li key={i}>
                  <button onClick={() => goTo(i + 1)} aria-current={line.idx === i + 1 ? "step" : undefined} className="rounded px-2 py-1 hover:bg-raised aria-[current]:bg-line">
                    {san}
                  </button>
                </li>
              ))}
              {!line.sans.length && <li className="text-muted">Your moves appear here.</li>}
            </ol>
            <label className="flex items-center justify-between gap-3 text-sm text-muted">
              Engine depth
              <select
                value={quality}
                onChange={(e) => {
                  const q = e.target.value as AnalysisQuality;
                  setQuality(q);
                  try {
                    localStorage.setItem("hindsight_quality", q);
                  } catch {}
                }}
                className="rounded-md border border-line bg-bg px-2 py-2 text-fg"
              >
                <option value="quick">Quick (depth {QUALITY_DEPTH.quick})</option>
                <option value="standard">Standard (depth {QUALITY_DEPTH.standard})</option>
                <option value="deep">Deep (depth {QUALITY_DEPTH.deep})</option>
              </select>
            </label>
            <div className="grid grid-cols-2 gap-1">
              <button
                onClick={() => {
                  saved.current = null; // keep the old line in history
                  setSelected(null);
                  if (line.idx !== 0) setFailed(new Set());
                  setLine(newLine(line.fens[0]));
                }}
                disabled={!line.sans.length}
                className={BUTTON}
              >
                Reset
              </button>
              <button
                onClick={() => {
                  show(setupFromFen(fen!) ?? setupFromFen(line.fens[0]) ?? START_SETUP);
                  setLine(null);
                }}
                className={BUTTON}
              >
                Edit setup
              </button>
              <button onClick={() => copy(fen!, "FEN copied.")} className={BUTTON}>
                Copy FEN
              </button>
              <button onClick={() => copy(`${location.origin}/position?${new URLSearchParams({ fen: fen! })}`, "Link copied.")} className={BUTTON}>
                <Icon name="link" size={16} />
                Share link
              </button>
            </div>
          </>
        ) : (
          <>
            <p className="text-sm text-muted">Pick a piece, then click squares to place it. Click the same piece again to remove it. You can also drag pieces to move them, or off the board to remove them.</p>
            <div className="grid grid-cols-2 gap-1">
              <button onClick={() => setPick(null)} aria-pressed={pick === null} className={`${BUTTON} aria-pressed:bg-fg aria-pressed:text-bg`}>
                Eraser
              </button>
              <button onClick={() => setFlipped((f) => !f)} className={BUTTON}>
                <Icon name="flip" size={16} />
                Flip board
              </button>
              <button onClick={() => show(START_SETUP)} className={BUTTON}>
                Start position
              </button>
              <button onClick={() => show(EMPTY_SETUP)} className={BUTTON}>
                Clear board
              </button>
            </div>
            <fieldset className="grid grid-cols-2 gap-1">
              <legend className="sr-only">Side to move</legend>
              {(["w", "b"] as const).map((side) => (
                <button
                  key={side}
                  onClick={() => show(editSetup(setup, { turn: side }))}
                  aria-pressed={setup.turn === side}
                  className={`${BUTTON} aria-pressed:bg-accent aria-pressed:text-[#141311]`}
                >
                  {side === "w" ? "White" : "Black"} to move
                </button>
              ))}
            </fieldset>
            {castles && (
              <fieldset className="flex flex-wrap gap-x-4 gap-y-1 text-sm">
                <legend className="mb-1 text-muted">Castling</legend>
                {[...castles].map((right) => (
                  <label key={right} className="flex min-h-8 items-center gap-1.5">
                    <input
                      type="checkbox"
                      checked={setup.castling.includes(right)}
                      onChange={() => show({ ...setup, castling: [...castles].filter((c) => (c === right) !== setup.castling.includes(c)).join("") })}
                      className="accent-accent"
                    />
                    {right === right.toUpperCase() ? "White" : "Black"} {right.toLowerCase() === "k" ? "O-O" : "O-O-O"}
                  </label>
                ))}
              </fieldset>
            )}
            <label className="text-sm text-muted">
              FEN
              <input
                ref={field}
                value={text}
                onChange={(e) => typeFen(e.target.value)}
                onFocus={(e) => e.target.select()}
                spellCheck={false}
                autoComplete="off"
                placeholder="Paste a FEN"
                className={`${FIELD} mt-1 text-fg`}
              />
            </label>
            <div className="grid grid-cols-2 gap-1">
              <button onClick={paste} className={BUTTON}>
                Paste FEN
              </button>
              <button onClick={() => copy(text, "FEN copied.")} className={BUTTON}>
                Copy FEN
              </button>
            </div>
            <div className="fixed inset-x-0 bottom-0 z-40 border-t border-line bg-surface p-3 lg:static lg:border-0 lg:p-0">
              {check.error && (
                <p role="alert" className="mb-2 text-center text-sm text-danger">
                  {check.error}
                </p>
              )}
              <button onClick={() => check.fen && open(check.fen)} disabled={!check.fen} className={`${PRIMARY} w-full`}>
                Analyze
              </button>
            </div>
          </>
        )}
        <p aria-live="polite" className="text-sm break-all text-muted empty:hidden">
          {status}
        </p>
      </div>

      <History items={history} onOpen={(e) => open(e.fen, e.moves)} />

      <dialog
        ref={dialog}
        onClose={() => setPromotion(null)}
        aria-label="Promote to"
        className="m-auto rounded-lg border border-line bg-surface p-4 text-fg backdrop:bg-black/60"
      >
        <p className="mb-3 font-bold">Promote to</p>
        <div className="flex gap-2">
          {["q", "r", "b", "n"].map((role) => {
            const piece = fen?.split(" ")[1] === "w" ? role.toUpperCase() : role;
            return (
              <button
                key={role}
                onClick={() => {
                  if (promotion) play(promotion.from, promotion.to, role);
                  dialog.current?.close();
                }}
                aria-label={ROLES[role as keyof typeof ROLES]}
                className="rounded-md bg-[#716d68] p-2 hover:brightness-125"
              >
                {/* eslint-disable-next-line @next/next/no-img-element -- static SVGs in a static export */}
                <img src={pieceSrc(piece)} alt="" width={44} height={44} />
              </button>
            );
          })}
        </div>
        <button onClick={() => dialog.current?.close()} className={`${BUTTON} mt-3 w-full`}>
          Cancel
        </button>
      </dialog>
    </div>
  );
}

function History({ items, onOpen }: { items: SavedPosition[]; onOpen: (entry: SavedPosition) => void }) {
  const [query, setQuery] = useState("");
  const [deleted, setDeleted] = useState<SavedPosition | null>(null);
  const shown = searchPositions(items, query);
  useEffect(() => {
    if (!deleted) return;
    const timer = window.setTimeout(() => setDeleted(null), 6000);
    return () => window.clearTimeout(timer);
  }, [deleted]);
  return (
    <section aria-labelledby="history" className="mt-6 lg:col-span-2">
      <h2 id="history" className="text-2xl font-extrabold tracking-[-0.03em]">
        History
      </h2>
      <p className="mt-1 text-sm text-muted">Positions you analyze are saved only in this browser.</p>
      {items.length > 0 && <input type="search" value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Filter by move, side or FEN" aria-label="Filter history" className={`${FIELD} mt-3 max-w-sm`} />}
      <div role="status">
        {deleted && (
          <p className="mt-3 flex items-center gap-3 text-sm">
            Position deleted.
            <button
              onClick={() => {
                restorePosition(deleted);
                setDeleted(null);
              }}
              className={BUTTON}
            >
              Undo
            </button>
          </p>
        )}
      </div>
      {!shown.length && <p className="mt-3 text-sm text-muted">{items.length ? "Nothing matches." : "No positions yet."}</p>}
      <ul className="mt-3 grid gap-2 sm:grid-cols-2 lg:grid-cols-3">
        {shown.map((e) => (
          <li key={e.id} className="flex items-stretch rounded-lg bg-surface">
            <button
              onClick={() => {
                onOpen(e);
              }}
              className="flex min-w-0 flex-1 items-center gap-3 rounded-lg p-3 text-left hover:bg-raised"
            >
              <MiniBoard fen={e.finalFen} flipped={e.fen.split(" ")[1] === "b"} className="size-20 shrink-0 sm:size-[88px]" />
              <span className="block min-w-0 flex-1">
                <span className="block font-bold">{stateLabel(e.finalFen)}</span>
                <span className="line-clamp-2 text-sm text-muted tabular-nums">{e.sans.length ? numberedMoves(e.fen, e.sans).join(" ") : e.fen}</span>
                <span className="block text-xs text-muted">{formatPositionDate(e.time)}</span>
              </span>
            </button>
            <button
              onClick={() => {
                deletePosition(e);
                setDeleted(e);
              }}
              aria-label={`Delete ${stateLabel(e.finalFen)}, ${formatPositionDate(e.time)}`}
              className="rounded-lg px-3 text-sm text-muted hover:text-danger"
            >
              Delete
            </button>
          </li>
        ))}
      </ul>
    </section>
  );
}
