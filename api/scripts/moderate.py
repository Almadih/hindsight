#!/usr/bin/env python3
"""List user reports, then delete the reported review or dismiss its reports.

  python3 api/scripts/moderate.py list
  python3 api/scripts/moderate.py delete <game_hash>    # the review and its reports
  python3 api/scripts/moderate.py dismiss <game_hash>   # only the reports

Add --local for the local database. A deleted review comes back if someone reviews the same game again.
"""

import argparse
import json
import re
import subprocess
from pathlib import Path

API_DIR = Path(__file__).resolve().parents[1]
LIST_SQL = (
    "SELECT r.game_hash, r.ply, r.reason, datetime(r.created_at, 'unixepoch') AS reported,"
    " g.white_username AS white, g.black_username AS black, g.game_hash IS NOT NULL AS stored"
    " FROM coach_reports r LEFT JOIN analyzed_games g ON g.game_hash = r.game_hash ORDER BY r.created_at"
)


def delete_sql(action: str, game_hash: str) -> str:
    """SQL for `delete` or `dismiss`. The strict hash check is what makes the string formatting safe."""
    if not re.fullmatch(r"[0-9a-f]{64}", game_hash):
        raise ValueError("game_hash must be 64 lowercase hex characters")
    sql = f"DELETE FROM coach_reports WHERE game_hash = '{game_hash}'"
    if action == "delete":
        sql = f"DELETE FROM analyzed_games WHERE game_hash = '{game_hash}'; {sql}"
    return sql


def run(sql: str, *, local: bool) -> list[dict]:
    cmd = ["uv", "run", "pywrangler", "d1", "execute", "DB", "--local" if local else "--remote", "--json", "--yes", "--command", sql]
    res = subprocess.run(cmd, cwd=API_DIR, text=True, capture_output=True, check=False)
    if res.returncode:
        raise SystemExit(res.stderr.strip() or res.stdout.strip())
    return json.loads(res.stdout[res.stdout.index("[") :])[0]["results"]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("action", choices=["list", "delete", "dismiss"])
    parser.add_argument("game_hash", nargs="?", default="")
    parser.add_argument("--local", action="store_true")
    opts = parser.parse_args()

    if opts.action == "list":
        rows = run(LIST_SQL, local=opts.local)
        for r in rows:
            # json.dumps escapes control characters: names and reasons are text from strangers.
            print(json.dumps(r), f"https://hindsight.almadih.dev/review?g={r['game_hash']}&ply={r['ply']}", sep="\n  ")
        print(f"{len(rows)} open report(s)")
        return
    try:
        sql = delete_sql(opts.action, opts.game_hash)
    except ValueError as e:
        parser.error(str(e))
    what = "the review and its reports" if opts.action == "delete" else "the reports, keeping the review,"
    if input(f"Permanently delete {what} for {opts.game_hash}? (y/N) ").strip().lower() != "y":
        raise SystemExit("Cancelled.")
    run(sql, local=opts.local)
    print("Done. Player pages can show an old summary until their cache expires.")


if __name__ == "__main__":
    main()
