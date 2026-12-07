"""Tests for the leaderboard API.

Lives in tests/backendtest.py; the app is in backend/main.py.
Run from the project root with:  python -m pytest tests/backendtest.py -v
Needs:  pip install pytest httpx   (httpx is required by FastAPI's TestClient)
"""
import importlib

import pytest
from fastapi.testclient import TestClient

APP_MODULE = "backend.main"


@pytest.fixture()
def app_module(tmp_path, monkeypatch):
    """Load the app with storage redirected to a temp dir and no sessions."""
    mod = importlib.import_module(APP_MODULE)
    storage = tmp_path / "storage"
    monkeypatch.setattr(mod, "STORAGE_DIR", storage)
    monkeypatch.setattr(mod, "ACCOUNTS_FILE", storage / "accounts.json")
    monkeypatch.setattr(mod, "LEADERBOARD_FILE", storage / "leaderboard.json")
    mod.sessions.clear()
    yield mod
    mod.sessions.clear()


@pytest.fixture()
def client(app_module):
    return TestClient(app_module.app)


def signup(client, username="alice", password="pw123"):
    return client.post("/signup", json={"username": username, "password": password})


def login_token(client, username="alice", password="pw123"):
    signup(client, username, password)
    r = client.post("/login", json={"username": username, "password": password})
    assert r.status_code == 200
    return r.json()["token"]


def auth(token):
    return {"Authorization": f"Bearer {token}"}


def submit(client, token, song, score):
    return client.post("/submitscore", json={"song": song, "score": score}, headers=auth(token))


def board(client, song):
    return client.get(f"/getleaderboard/{song}").json()[song]


# ---------------------------------------------------------------- root

def test_root(client):
    r = client.get("/")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


# ---------------------------------------------------------------- signup / login

def test_signup_creates_account(client, app_module):
    r = signup(client)
    assert r.status_code == 201
    accounts = app_module.load_accounts()
    assert "alice" in accounts
    # password must be hashed, never stored in plaintext
    assert accounts["alice"]["password_hash"] != "pw123"


def test_signup_duplicate_username(client):
    signup(client)
    r = signup(client, password="other")
    assert r.status_code == 409


def test_signup_missing_fields(client):
    r = client.post("/signup", json={"username": "x"})
    assert r.status_code == 422


def test_login_success_returns_token(client):
    signup(client)
    r = client.post("/login", json={"username": "alice", "password": "pw123"})
    assert r.status_code == 200
    assert len(r.json()["token"]) == 64  # token_hex(32)


def test_login_wrong_password(client):
    signup(client)
    r = client.post("/login", json={"username": "alice", "password": "nope"})
    assert r.status_code == 401


def test_login_unknown_user(client):
    r = client.post("/login", json={"username": "ghost", "password": "pw"})
    assert r.status_code == 401


def test_login_legacy_non_bcrypt_hash_fails_cleanly(client, app_module):
    # account saved by the old sha256 code should be a 401, not a 500
    app_module.save_accounts({"old": {"password_hash": "5e884898da28047151d0e56f8dc6292773603d0d6aabbdd62a11ef721d1542d8"}})
    r = client.post("/login", json={"username": "old", "password": "password"})
    assert r.status_code == 401


def test_each_login_gets_unique_token(client):
    t1 = login_token(client)
    r = client.post("/login", json={"username": "alice", "password": "pw123"})
    assert r.json()["token"] != t1


def test_hash_and_verify_helpers(app_module):
    h = app_module.hash_password("secret")
    assert h != "secret"
    assert app_module.verify_password("secret", h)
    assert not app_module.verify_password("wrong", h)
    # salted: same password hashes differently
    assert app_module.hash_password("secret") != h


# ---------------------------------------------------------------- logout / auth

def test_logout_invalidates_token(client):
    token = login_token(client)
    assert submit(client, token, "song", 10).status_code == 200
    assert client.post("/logout", headers=auth(token)).status_code == 200
    assert submit(client, token, "song", 20).status_code == 401


def test_logout_without_token_is_ok(client):
    assert client.post("/logout").status_code == 200


def test_submit_requires_token(client):
    r = client.post("/submitscore", json={"song": "s", "score": 1})
    assert r.status_code == 401


def test_submit_rejects_bad_token(client):
    r = submit(client, "not-a-real-token", "s", 1)
    assert r.status_code == 401


# ---------------------------------------------------------------- leaderboard

def test_get_leaderboard_empty_is_404(client):
    assert client.get("/getleaderboard/nothing").status_code == 404


def test_first_score_is_recorded(client):
    token = login_token(client)
    assert submit(client, token, "sugar", 500).status_code == 200
    assert board(client, "sugar") == [{"alice": 500}]


def test_scores_sorted_highest_first(client):
    for name, score in [("a", 100), ("b", 300), ("c", 200)]:
        submit(client, login_token(client, name), "sugar", score)
    assert board(client, "sugar") == [{"b": 300}, {"c": 200}, {"a": 100}]


def test_higher_score_replaces_own_entry(client):
    token = login_token(client)
    submit(client, token, "sugar", 100)
    submit(client, token, "sugar", 400)
    assert board(client, "sugar") == [{"alice": 400}]


def test_lower_score_does_not_replace_own_entry(client):
    token = login_token(client)
    submit(client, token, "sugar", 400)
    submit(client, token, "sugar", 100)
    assert board(client, "sugar") == [{"alice": 400}]


def test_improved_score_reorders_board(client):
    ta, tb = login_token(client, "a"), login_token(client, "b")
    submit(client, ta, "s", 100)
    submit(client, tb, "s", 200)
    submit(client, ta, "s", 300)
    assert board(client, "s") == [{"a": 300}, {"b": 200}]


def test_board_capped_at_top_n(client, app_module):
    n = app_module.TOP_N
    for i in range(n + 3):
        submit(client, login_token(client, f"p{i}"), "s", (i + 1) * 10)
    result = board(client, "s")
    assert len(result) == n
    scores = [next(iter(e.values())) for e in result]
    assert scores == sorted(scores, reverse=True)
    assert scores[0] == (n + 3) * 10  # best score kept
    assert min(scores) == 40 if n == 5 else True  # lowest scores pushed out


def test_new_top_score_pushes_out_lowest(client, app_module):
    n = app_module.TOP_N
    for i in range(n):
        submit(client, login_token(client, f"p{i}"), "s", (i + 1) * 10)  # 10, 20, ...
    submit(client, login_token(client, "newbie"), "s", 35)
    result = board(client, "s")
    names = [next(iter(e)) for e in result]
    assert len(result) == n
    assert "newbie" in names
    assert "p0" not in names  # the old lowest (10) was pushed out


def test_score_too_low_for_full_board_is_dropped(client, app_module):
    n = app_module.TOP_N
    for i in range(n):
        submit(client, login_token(client, f"p{i}"), "s", 1000 + i)
    submit(client, login_token(client, "loser"), "s", 1)
    assert all("loser" not in e for e in board(client, "s"))
    assert len(board(client, "s")) == n


def test_songs_are_independent(client):
    token = login_token(client)
    submit(client, token, "one", 10)
    submit(client, token, "two", 20)
    assert board(client, "one") == [{"alice": 10}]
    assert board(client, "two") == [{"alice": 20}]


def test_leaderboard_persists_to_disk(client, app_module):
    submit(client, login_token(client), "s", 42)
    assert app_module.load_leaderboard() == {"s": [{"alice": 42}]}


def test_submit_non_integer_score_rejected(client):
    token = login_token(client)
    r = client.post("/submitscore", json={"song": "s", "score": "lots"}, headers=auth(token))
    assert r.status_code == 422


# ---------------------------------------------------------------- insertSorted unit tests

def test_insert_sorted_empty(app_module):
    arr = []
    app_module.insertSorted(arr, "a", 5)
    assert arr == [{"a": 5}]


def test_insert_sorted_middle_and_ends(app_module):
    arr = [{"a": 30}, {"b": 20}, {"c": 10}]
    app_module.insertSorted(arr, "d", 25)
    app_module.insertSorted(arr, "e", 99)
    app_module.insertSorted(arr, "f", 1)
    assert [next(iter(e.values())) for e in arr] == [99, 30, 25, 20, 10, 1]


def test_insert_sorted_tie_with_lowest_score(app_module):
    arr = [{"a": 30}, {"b": 10}]
    app_module.insertSorted(arr, "c", 10)
    assert {"c": 10} in arr


def test_tied_scores_both_kept_via_api(client):
    submit(client, login_token(client, "a"), "s", 100)
    submit(client, login_token(client, "b"), "s", 100)
    names = {next(iter(e)) for e in board(client, "s")}
    assert names == {"a", "b"}
