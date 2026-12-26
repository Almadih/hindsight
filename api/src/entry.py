import asyncio
import hashlib
import html
import json
import logging
import re
import time
from typing import Literal

from fastapi import FastAPI, HTTPException, Path, Request
from fastapi.responses import JSONResponse, RedirectResponse
from pydantic import BaseModel, Field
from workers import fetch
from workers.asgi import entrypoint, env

from review.analyze import AnalysisError, AnalyzeRequest, analyze, parse_game
from review.coach import add_coach
from review.player import summarize
from review.fetchers import UpstreamError, fetch_game_by_url, fetch_games, parse_game_url
from review.store import (
    add_coach_report,
    allow_analysis,
    claim_ai_slot,
    count_app_check,
    get_review,
    platform_of,
    player_reviews,
    put_review,
    stored_accuracies,
)

GAMES_TTL = 300  # seconds a fetched game list stays in KV
GAME_URL_TTL = 3600  # seconds a single game fetched by URL stays in KV
# Hard ceiling on coach AI calls per rolling day; past it, reviews still work with fact-based comments.
AI_DAILY_CAP = 300

app = FastAPI()


class GameByUrlRequest(BaseModel):
    url: str = Field(max_length=500)


class CoachReportRequest(BaseModel):
    game_hash: str = Field(pattern=r"^[0-9a-f]{64}$")
    ply: int = Field(ge=0, le=1000)
    reason: str = Field(min_length=1, max_length=200)


@app.get("/api/health")
async def health():
    return {"ok": True}


DEFAULT_APP_CONFIG: dict[str, dict[str, str | None]] = {
    "android": {
        "latest_version": "0.0.0",
        "min_version": "0.0.0",
        "title": None,
        "message": None,
        "store_url": "https://hindsight.almadih.dev/download/hindsight.apk",
    },
    "ios": {
        "latest_version": "0.0.0",
        "min_version": "0.0.0",
        "title": None,
        "message": None,
        "store_url": None,
    },
}


GITHUB_APK_URL = "https://github.com/Almadih/hindsight/releases/latest/download/hindsight.apk"
# CI uploads each release to R2 at android/<tag>/hindsight.apk, then writes <tag> here.
APK_LATEST_KEY = "apk:android:latest"
RELEASE_TAG = re.compile(r"v\d{1,3}\.\d{1,3}\.\d{1,3}(?:[-+][0-9A-Za-z.-]{1,40})?")


@app.get("/download/hindsight.apk")
async def download_apk(env=env):
    """Stable download link: redirects to the current release's immutable copy in R2.

    Falls back to GitHub when R2 isn't configured or no release has been uploaded yet."""
    base = getattr(env, "APK_BASE_URL", None)
    tag = await env.CACHE.get(APK_LATEST_KEY)
    if base and tag and RELEASE_TAG.fullmatch(tag):
        url = f"{base.rstrip('/')}/android/{tag}/hindsight.apk"
    else:
        url = GITHUB_APK_URL
    return RedirectResponse(url, status_code=302, headers={"Cache-Control": "public, max-age=300"})


APP_VERSION = re.compile(r"\d{1,3}\.\d{1,3}\.\d{1,3}")


async def _count_app_check(request: Request, platform: str, version: str | None, env) -> None:
    """Anonymous daily active count. Fails open: counting must never break or block the update check."""
    try:
        salt = getattr(env, "STATS_SALT", None)
        if not salt:  # unsalted IP hashes can be brute-forced, so no secret means no counting
            return
        day = time.strftime("%Y-%m-%d", time.gmtime())
        ip = request.headers.get("cf-connecting-ip", "")
        visitor = hashlib.sha256(f"{salt}|{day}|{ip}".encode()).hexdigest()[:32]
        await count_app_check(env.DB, day, platform, visitor, version if version and APP_VERSION.fullmatch(version) else None)
    except Exception:
        pass


@app.get("/api/app-config")
async def app_config(request: Request, platform: Literal["android", "ios"] = "android", v: str | None = None, env=env):
    await _count_app_check(request, platform, v, env)
    cfg = dict(DEFAULT_APP_CONFIG[platform])
    if raw := await env.CACHE.get(f"app_config:{platform}"):
        try:
            override = json.loads(raw)
        except ValueError:
            override = None
        if isinstance(override, dict):
            for key in cfg:
                if key in override:
                    cfg[key] = override[key]
            for vkey in ("latest_version", "min_version"):
                if not isinstance(cfg[vkey], str):
                    cfg[vkey] = "0.0.0"
    return JSONResponse(content=cfg, headers={"Cache-Control": "public, max-age=300"})


USERNAME = Path(pattern=r"^[A-Za-z0-9_-]{1,30}$")


def _game_hash(pgn: str) -> str | None:
    try:
        return parse_game(pgn).hash
    except AnalysisError:
        return None


async def cached_games(env, platform: str, username: str) -> list[dict]:
    """Recent games from KV or upstream."""
    key = f"games:{platform}:{username.lower()}"
    if cached := await env.CACHE.get(key):
        return json.loads(cached)
    try:
        result = await fetch_games(fetch, platform, username)
    except UpstreamError as e:
        raise HTTPException(e.status, str(e)) from e
    await env.CACHE.put(key, json.dumps(result), {"expirationTtl": GAMES_TTL})
    return result


@app.get("/api/games/{platform}/{username}")
async def games(platform: Literal["chesscom", "lichess"], username: str = USERNAME, env=env):
    return {"games": await cached_games(env, platform, username)}


@app.post("/api/game-by-url")
async def game_by_url(req: GameByUrlRequest, env=env):
    ref = parse_game_url(req.url)
    if ref is None:
        raise HTTPException(422, "Paste a Chess.com or Lichess game link")
    key = ref.cache_key
    if cached := await env.CACHE.get(key):
        return json.loads(cached)
    try:
        game = await fetch_game_by_url(fetch, ref)
    except UpstreamError as e:
        raise HTTPException(e.status, str(e)) from e
    try:
        parsed = parse_game(game["pgn"])
    except AnalysisError as e:
        msg = "Only standard chess games are supported" if "standard" in str(e).lower() else "Could not read moves from that game"
        raise HTTPException(422, msg) from e
    result = {**game, "hash": parsed.hash}
    await env.CACHE.put(key, json.dumps(result), {"expirationTtl": GAME_URL_TTL})
    return result


@app.get("/api/player/{platform}/{username}")
async def player(platform: Literal["chesscom", "lichess"], username: str = USERNAME, env=env):
    """Recent games (marked when already reviewed) plus the player's reviewed history and recurring mistakes."""
    recent = await cached_games(env, platform, username)
    me = username.lower()
    if any("hash" not in g for g in recent):
        for g in recent:
            g.setdefault("hash", _game_hash(g["pgn"]))
        await env.CACHE.put(f"games:{platform}:{me}", json.dumps(recent), {"expirationTtl": GAMES_TTL})
    stored = await stored_accuracies(env.DB, [g["hash"] for g in recent if g.get("hash")])
    for g in recent:
        acc = stored.get(g.get("hash"))
        side = "white" if g["white"]["name"].lower() == me else "black" if g["black"]["name"].lower() == me else None
        g["reviewed"] = {"accuracy": acc[side]} if acc and side else None
    summary_key = f"player_summary:{platform}:{me}"
    if cached_summary := await env.CACHE.get(summary_key):
        summary = json.loads(cached_summary)
    else:
        summary = summarize(await player_reviews(env.DB, platform, username), username)
        await env.CACHE.put(summary_key, json.dumps(summary), {"expirationTtl": GAMES_TTL})
    return {"username": username, "platform": platform, "games": recent, **summary}


@app.get("/api/review/{game_hash}")
async def review(game_hash: str = Path(pattern=r"^[0-9a-f]{64}$"), env=env):
    """A shared review by its game hash: what share links (/review?g=<hash>) open."""
    if report := await get_review(env.DB, game_hash):
        return report
    raise HTTPException(404, "review not found")


REVIEW_BASE_URL = "https://hindsight.almadih.dev/review"
REPORT_WEBHOOK_TIMEOUT = 3.0


async def _notify_report_webhook(env, game_hash: str, ply: int, reason: str) -> None:
    """Best-effort alert webhook (Slack or Discord) for new reports. Fails open and never includes reporter IP."""
    try:
        url = getattr(env, "REPORT_WEBHOOK_URL", None)
        if not isinstance(url, str):
            return
        url = url.strip()
        if not url.startswith("https://"):
            return
        review_url = f"{REVIEW_BASE_URL}?g={game_hash}"
        title = f"New Hindsight report (ply {ply}): "
        payload = {
            # Slack reads `text` and pings on <!channel>, so escape it; Discord reads `content`.
            "text": f"{title}{html.escape(reason, quote=False)}\n{review_url}",
            "content": f"{title}{reason}\n{review_url}",
            "allowed_mentions": {"parse": []},
            "game_hash": game_hash,
            "ply": ply,
            "reason": reason,
            "url": review_url,
        }
        response = await asyncio.wait_for(
            fetch(url, method="POST", headers={"Content-Type": "application/json"}, body=json.dumps(payload)),
            timeout=REPORT_WEBHOOK_TIMEOUT,
        )
        if not 200 <= response.status < 300:
            logging.getLogger(__name__).warning("report webhook returned HTTP %s", response.status)
    except Exception:
        pass


async def _run_after_response(coro) -> None:
    """Hand `coro` to the Workers runtime's waitUntil so the client doesn't wait; await it where that's unavailable."""
    task = asyncio.ensure_future(coro)
    try:
        from pyodide.ffi import create_proxy
        from workers import wait_until

        proxy = create_proxy(task)
        task.add_done_callback(lambda _: proxy.destroy())
        wait_until(proxy)
    except Exception:
        await task


@app.post("/api/report")
async def report_coach(req: CoachReportRequest, request: Request, env=env):
    """Record a user report on a coach note, or on a game or player: then `reason` starts with "Game: " or "White/Black player: "."""
    reason = req.reason.strip()
    if not reason:
        raise HTTPException(422, "Please choose or enter a reason")
    ip = request.headers.get("cf-connecting-ip", "unknown")
    if not await add_coach_report(env.DB, req.game_hash, req.ply, reason, ip, int(time.time())):
        raise HTTPException(429, "Too many reports from your connection today. Try again later.")
    await _run_after_response(_notify_report_webhook(env, req.game_hash, req.ply, reason))
    return {"ok": True}


@app.post("/api/analyze")
async def analyze_game(req: AnalyzeRequest, request: Request, env=env):
    try:
        parsed = parse_game(req.pgn)
        if not req.fresh and (cached := await get_review(env.DB, parsed.hash)):
            return cached
        if req.evals is None:
            raise HTTPException(404, "not analyzed yet")
        # Only new analyses cost anything (CPU, and an AI call for shared ones), so only they are limited.
        # Counted in D1 rather than with Workers rate limits, which count per Cloudflare location.
        if not await allow_analysis(env.DB, request.headers.get("cf-connecting-ip", "unknown"), int(time.time())):
            raise HTTPException(429, "Too many new analyses from your connection. Try again later.")
        report = analyze(parsed, req.evals)
    except AnalysisError as e:
        raise HTTPException(422, str(e)) from e

    if req.fresh:
        # Private re-analysis: no AI spend, and the shared copy is never touched.
        await add_coach(report, None)
        return report
    use_ai = await claim_ai_slot(env.DB, parsed.hash, int(time.time()), AI_DAILY_CAP)
    await add_coach(report, (lambda model, inputs: env.AI.run(model, inputs)) if use_ai else None)
    await put_review(env.DB, report, req.pgn)
    plat = platform_of(report["headers"])
    if plat in ("chesscom", "lichess"):
        for side_key in ("White", "Black"):
            if name := report["headers"].get(side_key):
                await env.CACHE.delete(f"player_summary:{plat}:{name.lower()}")
    return report


Default = entrypoint(app)
