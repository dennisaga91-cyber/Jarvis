#!/usr/bin/env python3
import argparse
import http.server
import os
import socketserver
from urllib.parse import urlsplit


class PreviewHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, directory, token, **kwargs):
        self._root = os.path.realpath(directory)
        self._token_prefix = f"/{token}/"
        super().__init__(*args, directory=self._root, **kwargs)

    def _serve(self, method):
        path = urlsplit(self.path).path
        if not path.startswith(self._token_prefix):
            self.send_error(404)
            return
        self.path = "/" + path[len(self._token_prefix) :]
        method()

    def do_GET(self):
        self._serve(super().do_GET)

    def do_HEAD(self):
        self._serve(super().do_HEAD)

    def translate_path(self, path):
        candidate = os.path.realpath(super().translate_path(path))
        try:
            if os.path.commonpath((self._root, candidate)) != self._root:
                return os.path.join(self._root, ".jarvis-invalid-path")
        except ValueError:
            return os.path.join(self._root, ".jarvis-invalid-path")
        return candidate

    def list_directory(self, path):
        self.send_error(404)
        return None

    def end_headers(self):
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("X-Content-Type-Options", "nosniff")
        super().end_headers()

    def log_message(self, _format, *_args):
        return


class ThreadedServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--directory", required=True)
    parser.add_argument("--port", required=True, type=int)
    parser.add_argument("--token", required=True)
    args = parser.parse_args()
    if not os.path.isdir(args.directory) or not args.token:
        parser.error("directory must exist and token must be non-empty")

    def handler(*values, **kwargs):
        return PreviewHandler(
            *values, directory=args.directory, token=args.token, **kwargs
        )

    with ThreadedServer(("127.0.0.1", args.port), handler) as server:
        server.serve_forever()


if __name__ == "__main__":
    main()
