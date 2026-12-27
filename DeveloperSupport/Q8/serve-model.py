#!/usr/bin/env python3
"""Simulator-only model server. No directory listing or LAN interface."""
import argparse
import http.server
import re
import time
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser()
parser.add_argument("--port", default=18743, type=int)
parser.add_argument("--mbps", type=float, default=0, help="throttle in MB/s")
parser.add_argument("--fail-once", action="store_true", help="return a single HTTP 503")
parser.add_argument("--corrupt-once", action="store_true", help="send a single truncated body")
parser.add_argument("--weights", type=Path, default=ROOT / "BubbleTodo/Q8/Weights",
                    help="directory containing the two local GGUF test fixtures")
args = parser.parse_args()
ASSETS = {
    "/" + Path(name).name: (args.weights / Path(name).name, digest)
    for line in Path(__file__).with_name("weights.sha256").read_text().splitlines()
    if line.strip() for digest, name in [line.split()]
}
if not all(path.is_file() for path, _ in ASSETS.values()):
    parser.error("Specify --weights with a directory containing both V4 Q8 GGUF files.")

class Handler(http.server.BaseHTTPRequestHandler):
    def do_HEAD(self):
        self.serve(False)

    def do_GET(self):
        self.serve(True)

    def serve(self, body):
        path = urlsplit(self.path).path
        if path not in ASSETS:
            self.send_error(404)
            return
        if body and args.fail_once:
            args.fail_once = False
            self.send_error(503)
            return
        file, sha = ASSETS[path]
        info = file.stat()
        size = info.st_size
        if body and args.corrupt_once:
            args.corrupt_once = False
            size = 32768
        etag = '"' + sha + '"'
        modified = self.date_time_string(info.st_mtime)
        raw = self.headers.get("Range", "")
        if self.headers.get("If-Range") not in (None, etag, modified):
            raw = ""
        parts = re.fullmatch(r"bytes=(\d+)-(\d*)", raw)
        start = int(parts[1]) if parts else 0
        end = min(size - 1, int(parts[2])) if parts and parts[2] else size - 1
        if end < start:
            self.send_response(416)
            self.send_header("Content-Range", f"bytes */{size}")
            self.end_headers()
            return
        self.send_response(206 if parts else 200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(end - start + 1))
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("ETag", etag)
        self.send_header("Last-Modified", modified)
        if parts:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.end_headers()
        if not body:
            return
        print(f"{path} bytes {start}-{end}", flush=True)
        try:
            with file.open("rb") as f:
                f.seek(start)
                remaining = end - start + 1
                while remaining:
                    b = f.read(min(1 << 20, remaining))
                    if not b:
                        break
                    self.wfile.write(b)
                    remaining -= len(b)
                    if args.mbps > 0:
                        time.sleep(len(b) / (1_000_000 * args.mbps))
        except (BrokenPipeError, ConnectionResetError):
            pass

if __name__ == "__main__":
    print(f"BubbleTodo Q8 simulator · http://127.0.0.1:{args.port}/", flush=True)
    with http.server.ThreadingHTTPServer(("127.0.0.1", args.port), Handler) as server:
        server.serve_forever()
