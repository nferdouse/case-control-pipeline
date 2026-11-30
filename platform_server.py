#!/usr/bin/env python3
"""Local browser platform for the case-control pipeline.

Run from the project directory with: python3 platform_server.py
Then open http://localhost:8000
"""
from http.server import HTTPServer, SimpleHTTPRequestHandler
from pathlib import Path
import json, mimetypes, shutil, subprocess, urllib.parse
from email import policy
from email.parser import BytesParser

ROOT = Path(__file__).resolve().parent
UPLOADS = ROOT / "uploads"
RESULTS = ROOT / "results"
UPLOADS.mkdir(exist_ok=True)

class Handler(SimpleHTTPRequestHandler):
    def do_POST(self):
        if self.path != "/api/run":
            self.send_error(404); return
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length)
        message = BytesParser(policy=policy.default).parsebytes(b"Content-Type: " + self.headers["Content-Type"].encode() + b"\r\nMIME-Version: 1.0\r\n\r\n" + raw)
        item = next((part for part in message.iter_attachments() if part.get_param("name", header="content-disposition") == "csv"), None)
        filename = item.get_filename() if item else ""
        if item is None or not filename.lower().endswith(".csv"):
            self.reply({"ok":False,"error":"Please upload a CSV file."}, 400); return
        filename = Path(filename).name
        input_path = UPLOADS / filename
        input_path.write_bytes(item.get_payload(decode=True))
        command = ["bash", str(ROOT / "run_pipeline.sh"), str(input_path)]
        try:
            process = subprocess.run(command, cwd=ROOT, text=True, capture_output=True, timeout=300)
        except Exception as exc:
            self.reply({"ok":False,"error":str(exc)}, 500); return
        if process.returncode != 0:
            self.reply({"ok":False,"error":process.stdout + "\n" + process.stderr}, 422); return
        files = []
        for path in sorted(RESULTS.rglob("*")):
            if path.is_file(): files.append({"name":str(path.relative_to(RESULTS)),"url":"/results/" + urllib.parse.quote(str(path.relative_to(RESULTS)))} )
        report = (RESULTS / "data_quality_report.txt").read_text(errors="replace") if (RESULTS / "data_quality_report.txt").exists() else ""
        self.reply({"ok":True,"filename":filename,"log":process.stdout,"report":report,"files":files})

    def do_GET(self):
        if self.path in ("/", "/platform.html"):
            body = (ROOT / "platform.html").read_bytes()
            self.send_response(200); self.send_header("Content-Type", "text/html; charset=utf-8"); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body); return
        if self.path.startswith("/results/"):
            relative = urllib.parse.unquote(self.path[len("/results/"):]).lstrip("/")
            target = (RESULTS / relative).resolve()
            if RESULTS.resolve() not in target.parents: self.send_error(403); return
            if target.is_file():
                self.send_response(200); self.send_header("Content-Type", mimetypes.guess_type(str(target))[0] or "application/octet-stream"); self.end_headers(); self.wfile.write(target.read_bytes()); return
            self.send_error(404); return
        return super().do_GET()

    def reply(self, payload, code=200):
        body = json.dumps(payload).encode()
        self.send_response(code); self.send_header("Content-Type","application/json"); self.send_header("Content-Length",str(len(body))); self.end_headers(); self.wfile.write(body)

if __name__ == "__main__":
    print("Open http://localhost:8000 in your browser")
    HTTPServer(("127.0.0.1", 8000), Handler).serve_forever()
