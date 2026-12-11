// Tells IndexNow (Bing, Yandex, Naver, Seznam, Yep, Amazon) which sitemap pages changed in this deploy.
// Usage: node scripts/indexnow.mjs <live-sitemap-before-deploy.xml> <new-sitemap.xml>
import { readFileSync } from "node:fs";

const HOST = "hindsight.almadih.dev";
const KEY = "ac4f8523c6e9adec0a693b00ef093978"; // must match public/<KEY>.txt

/** Map of <loc> to <lastmod> ("" if none). */
export function parseSitemap(xml) {
  const map = new Map();
  for (const [, body] of xml.matchAll(/<url>([\s\S]*?)<\/url>/g)) {
    const loc = body.match(/<loc>\s*(.*?)\s*<\/loc>/)?.[1];
    if (loc) map.set(loc, body.match(/<lastmod>\s*(.*?)\s*<\/lastmod>/)?.[1] ?? "");
  }
  return map;
}

/** Pages added, with a changed lastmod, or removed. Empty when the old sitemap is unreadable. */
export function changedUrls(oldXml, newXml) {
  const before = parseSitemap(oldXml);
  if (before.size === 0) return []; // never mass-submit the whole site if the live fetch failed
  const after = parseSitemap(newXml);
  const changed = [...after].filter(([loc, mod]) => before.get(loc) !== mod).map(([loc]) => loc);
  const removed = [...before.keys()].filter((loc) => !after.has(loc));
  return [...changed, ...removed];
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const read = (p) => { try { return readFileSync(p, "utf8"); } catch { return ""; } };
  const urlList = changedUrls(read(process.argv[2]), read(process.argv[3]));
  if (urlList.length === 0) {
    console.log("IndexNow: no changed pages, nothing to submit.");
  } else {
    console.log(`IndexNow: submitting ${urlList.length} URL(s):\n  ${urlList.join("\n  ")}`);
    const res = await fetch("https://api.indexnow.org/indexnow", {
      method: "POST",
      headers: { "Content-Type": "application/json; charset=utf-8" },
      body: JSON.stringify({ host: HOST, key: KEY, urlList }),
    });
    // 200 received, 202 key check pending; 403/422 key or host problem; 429 too many, next deploy will retry.
    console.log(`IndexNow: HTTP ${res.status} ${await res.text()}`);
    if (!res.ok) process.exitCode = 1;
  }
}
