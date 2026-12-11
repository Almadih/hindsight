// Self-check for the IndexNow sitemap diff: `node scripts/indexnow.check.mjs`.
import assert from "node:assert/strict";
import { changedUrls } from "./indexnow.mjs";

const sm = (urls) => `return [\n${urls.map(([p, m]) => `    { url: \`\${SITE}${p}\`, lastModified: "${m}" },`).join("\n")}\n];`;
const old = sm([["/", "2026-01-01"], ["/b", "2026-01-01"], ["/gone", "2026-01-01"]]);
const next = sm([["/", "2026-01-01"], ["/b", "2026-02-01"], ["/new", "2026-02-01"]]);
const u = (p) => `https://hindsight.almadih.dev${p}`;

assert.deepEqual(changedUrls(old, next), [u("/b"), u("/new"), u("/gone")]);
assert.deepEqual(changedUrls(old, old), []);
assert.deepEqual(changedUrls("", next), [], "missing old sitemap.ts must submit nothing");
console.log("indexnow.check: ok");
