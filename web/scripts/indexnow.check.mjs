// Self-check for the IndexNow sitemap diff: `node scripts/indexnow.check.mjs`.
import assert from "node:assert/strict";
import { changedUrls } from "./indexnow.mjs";

const sm = (urls) =>
  `<?xml version="1.0"?><urlset>${urls.map(([l, m]) => `<url><loc>${l}</loc><lastmod>${m}</lastmod></url>`).join("")}</urlset>`;
const old = sm([["https://x/a", "2026-01-01"], ["https://x/b", "2026-01-01"], ["https://x/gone", "2026-01-01"]]);
const next = sm([["https://x/a", "2026-01-01"], ["https://x/b", "2026-02-01"], ["https://x/new", "2026-02-01"]]);

assert.deepEqual(changedUrls(old, next), ["https://x/b", "https://x/new", "https://x/gone"]);
assert.deepEqual(changedUrls(old, old), []);
assert.deepEqual(changedUrls("", next), [], "failed live fetch must submit nothing");
console.log("indexnow.check: ok");
