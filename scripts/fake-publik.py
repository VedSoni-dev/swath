#!/usr/bin/env python3
"""A stand-in for publik's sign-in service, for testing Swath's gate without an account.
usage: scripts/fake-publik.py &  then  PUBLIK_ORIGIN=http://localhost:8765 scripts/run-mac.sh start"""
import json
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

ORIGIN = "http://localhost:8765"
state = {"claimed": False, "installs": 0}

class Handler(BaseHTTPRequestHandler):
    def answer(self, body, kind="application/json", status=200):
        data = body.encode() if isinstance(body, str) else json.dumps(body).encode()
        self.send_response(status); self.send_header("content-type", kind); self.end_headers(); self.wfile.write(data)
    def log_message(self, *a): pass
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["content-length"])))
        body.pop("app_token", None)
        print("POST", self.path, json.dumps(body), flush=True)
        if self.path == "/api/v1/installs":
            state["installs"] += 1
            self.answer({"key": "pk_test", "install_id": body["install_id"], "embed_url": ORIGIN + "/embed/claim/test"}, status=201)
        else: self.answer({"ok": True}, status=202)
    def do_GET(self):
        print("GET", self.path, time.strftime("%H:%M:%S"), flush=True)
        if self.path == "/api/v1/wallet":
            self.answer({"claim_state": "claimed" if state["claimed"] else "anonymous", "embed_url": ORIGIN + "/embed/claim/test"})
        elif self.path.startswith("/embed/claim/"):
            self.answer("<meta name=viewport content='width=device-width'><h1>Pretend sign-in</h1><a href='/embed/done'>Finish</a><script>setTimeout(()=>location='/embed/done',2000)</script>", "text/html")
        elif self.path == "/embed/done":
            state["claimed"] = True; self.answer("<h1>Done</h1>", "text/html")
        else: self.answer("", status=404)

HTTPServer(("localhost", 8765), Handler).serve_forever()
