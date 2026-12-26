# Hindsight — Architecture & Roadmap (`v1.3.0`)

## 1. Overview

Hindsight is an open-source chess game review and position analysis platform for **Web** and **Android**. Users can load games from Chess.com or Lichess, paste a game link or PGN, or set up any FEN position. Engine analysis runs on the client device (zero server Stockfish compute), while a Cloudflare Python Worker handles classification, tactical facts, shared review caching, AI coaching, update alerts, and moderation.

---

## 2. System Architecture & Stack

### Clients
- **Web (`web/`):** Next.js static export (`web/out`) served from Cloudflare Workers Assets, client-side **WASM Stockfish**, interactive review board with sidelines, eval graph, position analysis, and public SEO guides.
- **Mobile (`mobile/`):** Flutter Android app with **native Stockfish**, **Shorebird** OTA patches (`.github/workflows/mobile.yml`), **Google Play** closed testing (`Alpha`), and **FCM** push topics:
  - `all`: sideloaded installs (APK / web download links allowed).
  - `play`: Google Play installs (never sent APK or sideload links; skip external update dialog).

### Backend (`api/`)
- **Runtime:** Cloudflare Python Worker (`FastAPI` + `python-chess`, Pyodide via `uv` and `pywrangler`), bound in `api/wrangler.toml`.
- **Storage:**
  - **D1 (`DB`):** shared review cache, rate limits, AI call cap, coach/game/player reports, and anonymous daily active app counts.
  - **KV (`CACHE`):** Chess.com / Lichess game lists (5 min TTL), single-game URL fetches (1 hr TTL), player summaries, `app_config:<platform>`, and `apk:android:latest`.
  - **R2 (`APK_BASE_URL`):** `hindsight-releases` bucket serving immutable release APKs at `https://dl.almadih.dev/android/<tag>/hindsight.apk`.
- **AI Coach:** **Cloudflare Workers AI** (`@cf/zai-org/glm-5.3`, `reasoning_effort="low"`, `minItems`/`maxItems` JSON schema) via `env.AI.run()`, capped at `AI_DAILY_CAP = 300` calls per rolling 24h in D1 `ai_calls`, with deterministic fact-based fallback.
- **Moderation & Alerts:** `POST /api/report` stores flags in `coach_reports` and optionally fires a fail-open JSON webhook when `REPORT_WEBHOOK_URL` is configured (no reporter IP is ever sent). Review and action queue via `api/scripts/moderate.py`.

---

## 3. API Routes (`api/src/entry.py`)

| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` | `/api/health` | Health check (`{"ok": true}`). |
| `GET` | `/download/hindsight.apk` | `302` redirect to latest R2 APK release (`apk:android:latest`), fallback to GitHub Releases. |
| `GET` | `/api/app-config` | Android/iOS update alert config from KV (`platform`, optional `v`); records anonymous DAU in `app_checks` when `STATS_SALT` is set. |
| `GET` | `/api/games/{platform}/{username}` | Recent Chess.com / Lichess games, cached in KV. |
| `POST` | `/api/game-by-url` | Fetch and parse a single Chess.com / Lichess game by validated URL, cached in KV. |
| `GET` | `/api/player/{platform}/{username}` | Recent games annotated with reviewed accuracies plus player summary & recurring mistakes. |
| `GET` | `/api/review/{game_hash}` | Shared review report by 64-hex game hash (version + lowercased players + start position + UCI moves). |
| `POST` | `/api/report` | Record a report on a coach note, game, or player (per-IP daily limit); fires optional fail-open `REPORT_WEBHOOK_URL`. |
| `POST` | `/api/analyze` | Return cached review or run classification, tactics, optional Workers AI coach, and D1 persistence. Supports `fresh=true` private re-analysis (no AI spend, no cache overwrite). |

---

## 4. D1 Schema (`api/schema.sql` & `api/migrations/`)

- **`analyzed_games`** (base + `0001_strip_eco_codes.sql`, indexes in `0002_ai_calls_and_platform_idx.sql`): `game_hash` PK, `platform`, `white_username`, `black_username`, ratings, accuracies, estimated Elos, `pgn`, `report_json`, `created_at`.
- **`analysis_requests`** (base): `(ip, created_at)` for atomic per-minute (`5`) and per-day (`60`) new-analysis limits. Rows older than 24h are pruned on each new analysis (`store.allow_analysis`).
- **`ai_calls`** (`0002_ai_calls_and_platform_idx.sql`): `(game_hash, created_at)` for atomic Workers AI deduplication and rolling 24h cap (`300`).
- **`coach_reports`** (`0003_coach_reports.sql`): `(id, game_hash, ply, reason, ip, created_at)` for user reports (per-IP limit `10/day`). Reporter `ip` is blanked at the next new analysis after 24h.
- **`app_checks`** (`0004_app_checks.sql`): `(day, platform, visitor, version)` for anonymous daily active app counts; `visitor = sha256(STATS_SALT|day|ip)[:32]` (IP never stored).

---

## 5. Shipped Milestones (through `v1.3.0`)

- [x] **Core review engine:** Win%, CAPS-style accuracy, phase breakdown, move classifications (`Book`, `Brilliant !!`, `Great !`, `Best`, `Excellent`, `Good`, `Inaccuracy ?!`, `Mistake ?`, `Miss`, `Blunder ??`), single-game Elo estimation, ECO opening book (`api/src/review/eco_data.py`), and `python-chess` tactical facts.
- [x] **Client Stockfish:** WASM Stockfish on web and native Stockfish on Android with zero server engine compute.
- [x] **Coach AI:** Workers AI `@cf/zai-org/glm-5.3` (`reasoning_effort="low"`) with JSON schema constraints, rolling daily cap, and deterministic fallback.
- [x] **Shared reviews & player pages:** D1 caching, game-by-URL lookup, player review history, and recurring mistake summaries.
- [x] **Interactive board & sidelines:** Evaluation bar/graph, best-move arrows, retry mistakes, and exploring sidelines on web and mobile.
- [x] **Position analysis (mobile & web):** Board setup / FEN paste, live evaluation, verdicts, best line, move input (legal-move dots on mobile; selected-square highlight on web), and on-device history.
- [x] **Release & update infra:** GitHub Actions Shorebird AAB + APK builds, R2 `/download/hindsight.apk`, `/api/app-config` update alerts, anonymous `app_checks` DAU counting, and FCM topic split (`all` vs `play`).
- [x] **Moderation & alerting:** `POST /api/report`, `api/scripts/moderate.py`, in-app report/block flows, and optional fail-open `REPORT_WEBHOOK_URL` webhook (no reporter IP).
- [x] **Google Play closed test:** App signing enrolled, `v1.2.0+16` released to Alpha closed test track with 12+ opted-in testers.

---

## 6. Remaining Items

- [ ] **Google Play production access:** Complete the 14-day closed test with 12+ active opted-in testers, then apply for production access in Play Console.
- [ ] **Enable report webhook:** Set `REPORT_WEBHOOK_URL` via `wrangler secret put REPORT_WEBHOOK_URL` for real-time report alerts alongside `api/scripts/moderate.py`.
- [ ] **SEO CTR review (~2027-01-04):** Check Google Search Console CTR experiment results before retitling guide pages.
- [ ] **Ongoing monitoring:** Watch `ai_calls` volume against `AI_DAILY_CAP = 300` before revisiting coach model/provider choices, and recount `/brilliant-move` stats as review volume grows.
