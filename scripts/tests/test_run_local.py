import contextlib
import importlib.util
import io
import json
from pathlib import Path
import socket
import threading
import unittest
from unittest.mock import patch
from urllib.request import urlopen


SCRIPT = Path(__file__).resolve().parents[1] / "run_local.py"
SPEC = importlib.util.spec_from_file_location("run_local", SCRIPT)
run_local = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(run_local)


class RunLocalTest(unittest.TestCase):
    def test_flutter_command_uses_local_v3_and_selected_renderer(self):
        expected = "--dart-define=PORTFOLIO_CONTENT_URL=http://127.0.0.1:8081/v3/projects.json"
        self.assertEqual(
            run_local.flutter_command("flutter", "chrome", wasm=True, port=8081),
            ["flutter", "run", "-d", "chrome", "--wasm", expected],
        )
        self.assertEqual(
            run_local.flutter_command("flutter", "web-server", wasm=False, port=9000),
            [
                "flutter",
                "run",
                "-d",
                "web-server",
                "--dart-define=PORTFOLIO_CONTENT_URL=http://127.0.0.1:9000/v3/projects.json",
            ],
        )

    def test_local_server_serves_catalogs_with_cors_and_no_store(self):
        server = run_local.make_server(0)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            port = server.server_address[1]
            url = f"http://127.0.0.1:{port}/v3/projects.json"
            with patch.object(run_local.ContentHandler, "log_message"):
                with urlopen(url) as response:
                    self.assertEqual(response.status, 200)
                    self.assertEqual(response.url, url)
                    self.assertEqual(response.headers.get("Access-Control-Allow-Origin"), "*")
                    self.assertEqual(response.headers.get("Cache-Control"), "no-store")
                    self.assertEqual(response.headers.get_content_type(), "application/json")
                    self.assertEqual(response.headers.get_content_charset(), "utf-8")
                    self.assertEqual(
                        json.load(response),
                        json.loads((Path(__file__).resolve().parents[2] / "content/v3/projects.json").read_text(encoding="utf-8")),
                    )
        finally:
            server.shutdown()
            server.server_close()
            thread.join(timeout=5)

    def test_missing_flutter_stops_server_and_returns_failure(self):
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            port = listener.getsockname()[1]
        stderr = io.StringIO()
        stdout = io.StringIO()
        with contextlib.redirect_stderr(stderr), contextlib.redirect_stdout(stdout):
            code = run_local.main(
                ["--port", str(port), "--flutter", "/path/that/does/not/exist"]
            )
        self.assertEqual(code, 127)
        self.assertIn("Flutter executable not found", stderr.getvalue())
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", port))

    def test_unlaunchable_flutter_stops_server_and_reports_os_error(self):
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            port = listener.getsockname()[1]
        stderr = io.StringIO()
        stdout = io.StringIO()
        with (
            patch.object(
                run_local.subprocess,
                "Popen",
                side_effect=PermissionError("Permission denied"),
            ),
            contextlib.redirect_stderr(stderr),
            contextlib.redirect_stdout(stdout),
        ):
            code = run_local.main(
                ["--port", str(port), "--flutter", "/path/without/permission"]
            )
        self.assertEqual(code, 126)
        self.assertIn("Could not start Flutter executable", stderr.getvalue())
        self.assertIn("Permission denied", stderr.getvalue())
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", port))


if __name__ == "__main__":
    unittest.main()
