#!/usr/bin/env python3
"""Tiny local stand-in for the Gemini generateContent endpoint, for testing GeminiHttpTransport.
Usage: python3 tools/mock_gemini_server.py 8765
Then:  GEMINI_MOCK_URL=http://127.0.0.1:8765/v1beta ./run_tests.sh
Requires header x-goog-api-key; returns a canned in-character JSON line.
"""
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

class H(BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get("Content-Length", 0))
        body = json.loads(self.rfile.read(n) or b"{}")
        if not self.headers.get("x-goog-api-key"):
            self.send_response(401); self.end_headers(); self.wfile.write(b'{"error":"no key"}'); return
        if ":generateContent" not in self.path or "systemInstruction" not in body:
            self.send_response(400); self.end_headers(); self.wfile.write(b'{"error":"bad request"}'); return
        text = json.dumps({"line": "Hello from the mock orchard.", "emotion": "warm", "intent": "greet"})
        out = {"candidates": [{"content": {"parts": [{"text": text}]}, "finishReason": "STOP"}]}
        data = json.dumps(out).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
    def log_message(self, *a): pass

HTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 8765), H).serve_forever()
