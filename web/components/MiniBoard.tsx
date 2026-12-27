import { pieceSrc } from "@/lib/pieces";

type Props = {
  fen: string;
  flipped?: boolean;
  className?: string;
};

/** Lightweight static 8x8 board preview (no react-chessboard, animations, or coordinates). */
export function MiniBoard({ fen, flipped = false, className = "" }: Props) {
  const ranks = (fen.split(" ")[0] ?? "").split("/");
  const rows: (string | null)[][] = Array.from({ length: 8 }, () => Array<string | null>(8).fill(null));
  for (let r = 0; r < 8 && r < ranks.length; r++) {
    let f = 0;
    for (const c of ranks[r]) {
      if (c >= "1" && c <= "8") f += Number(c);
      else if (f < 8) rows[r][f++] = c;
    }
  }

  return (
    <span aria-hidden="true" className={`grid aspect-square grid-cols-8 grid-rows-8 overflow-hidden rounded-md ${className}`}>
      {Array.from({ length: 64 }, (_, i) => {
        const y = Math.floor(i / 8);
        const x = i % 8;
        const r = flipped ? 7 - y : y;
        const f = flipped ? 7 - x : x;
        const piece = rows[r][f];
        return (
          <span key={i} className="block" style={{ backgroundColor: (x + y) % 2 === 0 ? "#ebecd0" : "#739552" }}>
            {piece && (
              // eslint-disable-next-line @next/next/no-img-element -- static SVGs; next/image adds nothing in a static export
              <img src={pieceSrc(piece)} alt="" draggable={false} className="pointer-events-none size-full select-none" />
            )}
          </span>
        );
      })}
    </span>
  );
}
