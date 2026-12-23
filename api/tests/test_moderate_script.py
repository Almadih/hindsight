"""Tests for the SQL in api/scripts/moderate.py, run against the real schema."""

import sqlite3
import sys
from pathlib import Path

import pytest

API_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(API_DIR / "scripts"))

import moderate  # noqa: E402

A, B = "a" * 64, "b" * 64


@pytest.fixture
def db():
    conn = sqlite3.connect(":memory:")
    conn.executescript((API_DIR / "schema.sql").read_text())
    for h in (A, B):
        conn.execute("INSERT INTO analyzed_games (game_hash, white_username, pgn, report_json) VALUES (?, 'x', '', '{}')", (h,))
        conn.execute("INSERT INTO coach_reports (game_hash, ply, reason, ip, created_at) VALUES (?, 0, 'Game: Other', '', 1)", (h,))
    return conn


def hashes(conn, table):
    return {r[0] for r in conn.execute(f"SELECT game_hash FROM {table}")}


def test_delete_removes_only_that_review_and_its_reports(db):
    db.executescript(moderate.delete_sql("delete", A))
    assert hashes(db, "analyzed_games") == {B} == hashes(db, "coach_reports")
    assert [r[0] for r in db.execute(moderate.LIST_SQL)] == [B]


def test_dismiss_keeps_the_review(db):
    db.executescript(moderate.delete_sql("dismiss", A))
    assert hashes(db, "analyzed_games") == {A, B}
    assert hashes(db, "coach_reports") == {B}


def test_rejects_anything_but_a_hash():
    for bad in ("", "A" * 64, "a" * 63, "a" * 64 + "\n", "' OR 1=1 --"):
        with pytest.raises(ValueError):
            moderate.delete_sql("delete", bad)
