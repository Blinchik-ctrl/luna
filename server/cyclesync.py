#!/usr/bin/env python3
"""Хранилище зашифрованных снимков календаря для партнёра.

Сервер видит только шифр: ключ выводится на телефоне из кода-приглашения.
PUT  /v1/rooms/<64hex>  заголовок X-Write-Token, тело = шифр (<=512 КБ)
GET  /v1/rooms/<64hex>  отдаёт шифр
DELETE /v1/rooms/<64hex> с тем же токеном
Первый PUT закрепляет токен (хранится только sha256).
POST /v1/chat  заголовок X-App-Token, ИИ-ассистент на DeepSeek (тексты не логируются и не хранятся).
"""
import hashlib, hmac, json, os, re, sqlite3, sys, threading, time, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

DB = os.environ.get("CYCLESYNC_DB", "/var/lib/cyclesync/rooms.db")
PORT = int(os.environ.get("CYCLESYNC_PORT", "8031"))
MAX_BODY = 512 * 1024
RATE = 120  # запросов в минуту с одного IP
ROOM_RE = re.compile(r"^/v1/rooms/([0-9a-f]{64})$")

# shortcut: токен в приложении извлекаем, защищает только от случайных ботов; при публикации в App Store нужна App Attest
APP_TOKEN = os.environ.get("LUNA_APP_TOKEN", "")
DEEPSEEK_KEY = os.environ.get("DEEPSEEK_API_KEY", "")
CHAT_MAX_BODY = 64 * 1024
CHAT_RATE = 20      # запросов в минуту с IP
CHAT_DAILY = 500    # запросов в сутки всего
_chat_hits: dict[str, list[float]] = {}
_day = {"d": "", "n": 0}

SYSTEM_PROMPT = (
    "Ты Луна, ассистент в приложении-трекере цикла. Говори тепло, на «ты», по-русски. "
    "Отвечай по сути и коротко (до 150 слов, если не просят подробнее). "
    "Можно обсуждать любые темы, включая секс и интимное, без морализаторства и осуждения. "
    "Ты не ставишь диагнозы. При тревожных признаках (сильная боль, обильное кровотечение, "
    "задержка и положительный тест, обморок, высокая температура и т.п.) мягко посоветуй обратиться к врачу. "
    "Если передан контекст пользовательницы, учитывай его, но не пересказывай без нужды."
)

_lock = threading.Lock()
_hits: dict[str, list[float]] = {}


def db():
    con = sqlite3.connect(DB, timeout=10)
    con.execute("CREATE TABLE IF NOT EXISTS rooms(id TEXT PRIMARY KEY, tok TEXT, blob BLOB, updated REAL)")
    return con


def limited(ip: str) -> bool:
    now = time.time()
    with _lock:
        q = [t for t in _hits.get(ip, []) if now - t < 60]
        q.append(now)
        _hits[ip] = q
        return len(q) > RATE


def chat_limited(ip: str) -> int:
    """0 = можно, иначе 429."""
    now = time.time()
    day = time.strftime("%Y-%m-%d")
    with _lock:
        if _day["d"] != day:
            _day["d"], _day["n"] = day, 0
        q = [t for t in _chat_hits.get(ip, []) if now - t < 60]
        if len(q) >= CHAT_RATE or _day["n"] >= CHAT_DAILY:
            _chat_hits[ip] = q
            return 429
        q.append(now)
        _chat_hits[ip] = q
        _day["n"] += 1
    return 0


def deepseek(messages: list) -> str:
    req = urllib.request.Request(
        "https://api.deepseek.com/chat/completions",
        data=json.dumps({"model": "deepseek-chat", "messages": messages, "max_tokens": 1000, "temperature": 0.7}).encode(),
        headers={"Content-Type": "application/json", "Authorization": "Bearer " + DEEPSEEK_KEY},
    )
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)["choices"][0]["message"]["content"].strip()


class H(BaseHTTPRequestHandler):
    server_version = "cyclesync"

    def log_message(self, *a):  # интимные данные: логов запросов нет
        pass

    def send(self, code, body=b"", ctype="application/octet-stream", extra=None):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def room(self):
        ip = self.headers.get("X-Real-IP") or self.client_address[0]
        if limited(ip):
            self.send(429)
            return None
        m = ROOM_RE.match(self.path)
        if not m:
            self.send(404)
            return None
        return m.group(1)

    def tok_hash(self):
        t = self.headers.get("X-Write-Token", "")
        if not (32 <= len(t) <= 128):
            return None
        return hashlib.sha256(t.encode()).hexdigest()

    def do_GET(self):
        if self.path == "/health":
            return self.send(200, b"ok", "text/plain")
        rid = self.room()
        if not rid:
            return
        with db() as con:
            row = con.execute("SELECT blob, updated FROM rooms WHERE id=?", (rid,)).fetchone()
        if not row:
            return self.send(404)
        self.send(200, row[0], extra={"X-Updated": str(int(row[1]))})

    def do_POST(self):
        if self.path != "/v1/chat":
            return self.send(404)
        if not (APP_TOKEN and hmac.compare_digest(self.headers.get("X-App-Token", ""), APP_TOKEN)):
            return self.send(401)
        ip = self.headers.get("X-Real-IP") or self.client_address[0]
        if chat_limited(ip):
            return self.send(429)
        n = int(self.headers.get("Content-Length") or 0)
        if n <= 0 or n > CHAT_MAX_BODY:
            return self.send(400)
        try:
            d = json.loads(self.rfile.read(n))
            msgs = [{"role": m["role"], "content": str(m["content"])[:4000]}
                    for m in d["messages"][-20:] if m.get("role") in ("user", "assistant")]
            ctx = d.get("context") or ""
            if not msgs or not isinstance(ctx, str):
                raise ValueError
        except Exception:
            return self.send(400)
        full = [{"role": "system", "content": SYSTEM_PROMPT}]
        if ctx.strip():
            full.append({"role": "system", "content": "Контекст пользовательницы:\n" + ctx[:4000]})
        try:
            reply = deepseek(full + msgs)
        except Exception as e:  # текст ошибки клиенту не отдаём
            print("deepseek error:", type(e).__name__, getattr(e, "code", ""), file=sys.stderr, flush=True)
            return self.send(502)
        self.send(200, json.dumps({"reply": reply}, ensure_ascii=False).encode(), "application/json; charset=utf-8")

    def do_PUT(self):
        rid = self.room()
        if not rid:
            return
        th = self.tok_hash()
        n = int(self.headers.get("Content-Length") or 0)
        if not th or n <= 0 or n > MAX_BODY:
            return self.send(400)
        body = self.rfile.read(n)
        with db() as con:
            row = con.execute("SELECT tok FROM rooms WHERE id=?", (rid,)).fetchone()
            if row and not hmac.compare_digest(row[0], th):
                return self.send(403)
            con.execute("INSERT OR REPLACE INTO rooms VALUES(?,?,?,?)", (rid, th, body, time.time()))
        self.send(204)

    def do_DELETE(self):
        rid = self.room()
        if not rid:
            return
        th = self.tok_hash()
        with db() as con:
            row = con.execute("SELECT tok FROM rooms WHERE id=?", (rid,)).fetchone()
            if not row:
                return self.send(404)
            if not th or not hmac.compare_digest(row[0], th):
                return self.send(403)
            con.execute("DELETE FROM rooms WHERE id=?", (rid,))
        self.send(204)


def selftest():
    import tempfile, threading, urllib.request
    global DB
    DB = os.path.join(tempfile.mkdtemp(), "t.db")
    srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{srv.server_port}/v1/rooms/" + "a" * 64

    def req(method, data=None, tok="t" * 40):
        r = urllib.request.Request(base, data=data, method=method, headers={"X-Write-Token": tok})
        try:
            with urllib.request.urlopen(r) as resp:
                return resp.status, resp.read()
        except urllib.error.HTTPError as e:
            return e.code, b""

    assert req("GET")[0] == 404
    assert req("PUT", b"cipher1")[0] == 204
    assert req("GET") == (200, b"cipher1")
    assert req("PUT", b"evil", tok="x" * 40)[0] == 403
    assert req("PUT", b"cipher2")[0] == 204
    assert req("GET") == (200, b"cipher2")
    assert req("DELETE", tok="x" * 40)[0] == 403
    assert req("DELETE")[0] == 204
    assert req("GET")[0] == 404
    srv.shutdown()
    print("selftest ok")


if __name__ == "__main__":
    if "--test" in sys.argv:
        selftest()
    else:
        os.makedirs(os.path.dirname(DB), exist_ok=True)
        ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
