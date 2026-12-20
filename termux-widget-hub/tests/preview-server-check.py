#!/usr/bin/env python3
import http.client
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path


server_script = Path(__file__).resolve().parents[1] / "lib" / "preview_server.py"
token = "private-test-token"

with tempfile.TemporaryDirectory() as temporary_directory:
    root = Path(temporary_directory)
    (root / "index.html").write_text("private preview", encoding="utf-8")
    (root / "sibling.txt").write_text("not public", encoding="utf-8")
    (root / "private-folder").mkdir()
    (root / "private-folder" / "sibling.txt").write_text(
        "not listed", encoding="utf-8"
    )
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    process = subprocess.Popen(
        [
            sys.executable,
            str(server_script),
            "--directory",
            str(root),
            "--port",
            str(port),
            "--token",
            token,
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    try:
        for _ in range(50):
            try:
                connection = http.client.HTTPConnection("127.0.0.1", port, timeout=1)
                connection.request("GET", f"/{token}/index.html")
                response = connection.getresponse()
                body = response.read()
                if response.status == 200:
                    if response.getheader("Referrer-Policy") != "no-referrer":
                        raise SystemExit("Preview response does not suppress referrers.")
                    break
            except OSError:
                pass
            time.sleep(0.1)
        else:
            raise SystemExit("Preview server did not start.")
        if body != b"private preview":
            raise SystemExit("Preview content was not served as expected.")

        connection = http.client.HTTPConnection("127.0.0.1", port, timeout=1)
        connection.request("GET", "/index.html")
        if connection.getresponse().status != 404:
            raise SystemExit("Preview was accessible without its token.")

        connection = http.client.HTTPConnection("127.0.0.1", port, timeout=1)
        connection.request("GET", f"/{token}/private-folder/")
        if connection.getresponse().status != 404:
            raise SystemExit("Directory listing was not blocked.")
    finally:
        process.terminate()
        process.wait(timeout=5)

print("Preview-Server-Zugriffsschutz erfolgreich.")
