import type { MetadataRoute } from "next";
import { SITE } from "@/lib/site";

export const dynamic = "force-static";

// lastModified is the date each page's content last changed: bump it by hand when you edit that page.
export default function sitemap(): MetadataRoute.Sitemap {
  return [
    { url: `${SITE}/`, lastModified: "2026-12-11" },
    { url: `${SITE}/position`, lastModified: "2026-12-26" },
    { url: `${SITE}/how-it-works`, lastModified: "2026-12-11" },
    { url: `${SITE}/how-to-review-a-chess-game`, lastModified: "2026-12-03" },
    { url: `${SITE}/brilliant-move`, lastModified: "2026-12-25" },
    { url: `${SITE}/chess-accuracy`, lastModified: "2026-12-03" },
    { url: `${SITE}/chess-move-classifications`, lastModified: "2026-12-11" },
    { url: `${SITE}/great-move`, lastModified: "2026-12-21" },
    { url: `${SITE}/blunder-mistake-inaccuracy`, lastModified: "2026-12-11" },
    { url: `${SITE}/miss-in-chess`, lastModified: "2026-12-21" },
    { url: `${SITE}/game-rating`, lastModified: "2026-12-11" },
    { url: `${SITE}/privacy`, lastModified: "2026-12-26" },
    { url: `${SITE}/terms`, lastModified: "2026-12-23" },
  ];
}
