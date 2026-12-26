#!/usr/bin/env python3
"""Run the Flutter app against a loopback-only local content server."""

import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import shlex
import subprocess
import sys
import threading


ROOT = Path(__file__).resolve().parents[1]
CONTENT = ROOT / "content"


class ContentHandler(SimpleHTTPRequestHandler):
    extensions_map = {
        **SimpleHTTPRequestHandler.extensions_map,
        ".json": "application/json; charset=utf-8",
    }

    def end_headers(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


def make_server(port, directory=CONTENT):
    return ThreadingHTTPServer(
        ("127.0.0.1", port),
        partial(ContentHandler, directory=str(directory)),
    )


def flutter_command(flutter, device, *, wasm, port):
    command = [flutter, "run", "-d", device]
    if wasm:
        command.append("--wasm")
    command.append(
        f"--dart-define=PORTFOLIO_CONTENT_URL=http://127.0.0.1:{port}/v3/projects.json"
    )
    return command


def stop_process(process):
    if process.poll() is not None:
        return
    try:
        process.terminate()
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()
    except ProcessLookupError:
        pass


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8081, help="loopback port (default: 8081)")
    parser.add_argument("--device", default="chrome", help="Flutter device (default: chrome)")
    parser.add_argument("--flutter", default="flutter", help="Flutter executable or path")
    parser.add_argument(
        "--js",
        action="store_true",
        help="run the JavaScript build instead of WebAssembly",
    )
    args = parser.parse_args(argv)
    if not 1 <= args.port <= 65535:
        parser.error("--port must be between 1 and 65535")

    try:
        server = make_server(args.port)
    except OSError as error:
        print(
            f"Could not start content server on 127.0.0.1:{args.port}: {error}",
            file=sys.stderr,
        )
        return 1
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    content_url = f"http://127.0.0.1:{args.port}/v3/projects.json"
    command = flutter_command(
        args.flutter,
        args.device,
        wasm=not args.js,
        port=args.port,
    )
    print(f"Content server: {content_url} (loopback only)", flush=True)
    print(f"Running: {shlex.join(command)}", flush=True)

    process = None
    try:
        try:
            process = subprocess.Popen(command, cwd=ROOT)
        except FileNotFoundError:
            print(
                f"Flutter executable not found: {args.flutter}",
                file=sys.stderr,
            )
            return 127
        except OSError as error:
            print(
                f"Could not start Flutter executable {args.flutter}: {error}",
                file=sys.stderr,
            )
            return 126
        try:
            return process.wait()
        except KeyboardInterrupt:
            stop_process(process)
            return 130
    finally:
        if process is not None:
            stop_process(process)
        server.shutdown()
        server.server_close()
        thread.join(timeout=5)


if __name__ == "__main__":
    sys.exit(main())
