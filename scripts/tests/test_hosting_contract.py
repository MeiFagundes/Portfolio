"""Static contract checks for the deployed-layout Hosting configuration.

These checks read ``firebase.json`` and ``.firebaserc`` and apply the documented
extglob/negation semantics to the request paths the app and its demos use. They
are configuration evidence only: they do not prove live Firebase edge behaviour
and they neither deploy nor contact Firebase.
"""

import json
import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CONFIG = json.loads((ROOT / "firebase.json").read_text(encoding="utf-8"))
TARGETS = {site["target"]: site for site in CONFIG["hosting"]}
APP = TARGETS["app"]
LUMI = TARGETS["lumi"]
LUMI_DESTINATION = "https://instance-20261226-054525.tail578f4c.ts.net/"
REVALIDATE = "no-cache, max-age=0, must-revalidate"
APP_EXECUTABLES = (
    "/main.dart.js",
    "/main.dart.mjs",
    "/main.dart.wasm",
    "/flutter_bootstrap.js",
    "/flutter.js",
    "/flutter_service_worker.js",
    "/canvaskit/skwasm.js",
    "/canvaskit/skwasm.wasm",
    "/canvaskit/chromium/canvaskit.wasm",
)
DEMO_ROUTES = ("pokedex", "my-quimica-lab", "phaser-poc", "polaris-ai")
CONTENT_HEADERS = {
    "Access-Control-Allow-Origin": "*",
    "Cache-Control": "public, max-age=60, s-maxage=60",
    "Content-Type": "application/json; charset=utf-8",
}


def _group(pattern, start, separator):
    """Split a nested extglob/brace group starting just after its opener."""
    depth, alternatives, current, index = 1, [], [], start
    while index < len(pattern):
        character = pattern[index]
        if character in "({":
            depth += 1
        elif character in ")}":
            depth -= 1
            if depth == 0:
                alternatives.append("".join(current))
                return alternatives, index + 1
        if depth == 1 and character == separator:
            alternatives.append("".join(current))
            current = []
        else:
            current.append(character)
        index += 1
    raise ValueError(f"unbalanced group in pattern: {pattern!r}")


def _translate(pattern):
    """Translate a Firebase Hosting glob into an anchored regular expression."""
    parts, index = [], 0
    while index < len(pattern):
        if pattern.startswith("**/", index):
            parts.append("(?:.*/)?")
            index += 3
        elif pattern.startswith("**", index):
            parts.append(".*")
            index += 2
        elif pattern[index] == "*":
            parts.append("[^/]*")
            index += 1
        elif pattern[index] == "?":
            parts.append("[^/]")
            index += 1
        elif pattern.startswith("@(", index):
            alternatives, index = _group(pattern, index + 2, "|")
            parts.append("(?:" + "|".join(_translate(alt) for alt in alternatives) + ")")
        elif pattern[index] == "{":
            alternatives, index = _group(pattern, index + 1, ",")
            parts.append("(?:" + "|".join(_translate(alt) for alt in alternatives) + ")")
        else:
            parts.append(re.escape(pattern[index]))
            index += 1
    return "".join(parts)


class Glob:
    """A Hosting ``source`` pattern, including its optional ``!`` exclusion."""

    def __init__(self, source):
        self.source = source
        self.excluded = source.startswith("!")
        inner = source[1:] if self.excluded else source
        self._regex = re.compile(_translate(inner.lstrip("/")) + r"\Z")

    def matches(self, path):
        hit = bool(self._regex.match(path.lstrip("/")))
        return not hit if self.excluded else hit


def headers_for(site, path):
    found = {}
    for block in site.get("headers", []):
        if Glob(block["source"]).matches(path):
            for header in block["headers"]:
                found.setdefault(header["key"].lower(), set()).add(header["value"])
    return found


class AppDeliveryTest(unittest.TestCase):
    def test_app_site_still_serves_the_flutter_build(self):
        self.assertEqual(APP["public"], "build/web")
        self.assertEqual(set(TARGETS), {"app", "content", "contentDev", "lumi"})

    def test_document_routes_are_not_redirected_or_rewritten_elsewhere(self):
        self.assertNotIn("redirects", APP)
        self.assertNotIn("cleanUrls", APP)
        self.assertNotIn("trailingSlash", APP)

    def test_single_spa_fallback_targets_the_shell(self):
        rewrites = APP["rewrites"]
        fallbacks = [item for item in rewrites if item["destination"] == "/index.html"]
        self.assertEqual(len(fallbacks), 1)
        self.assertIs(fallbacks[0], rewrites[-1])
        self.assertTrue(fallbacks[0]["source"].startswith("!"), fallbacks[0]["source"])

    def test_localized_documents_are_served_by_explicit_rewrites(self):
        rewrites = {item["source"]: item["destination"] for item in APP["rewrites"]}
        self.assertEqual(rewrites["/pt"], "/pt/index.html")
        self.assertEqual(rewrites["/en"], "/en/index.html")
        for source, destination in rewrites.items():
            if not source.startswith("!"):
                with self.subTest(source=source):
                    self.assertNotIn("watch", source.lower())
                    self.assertNotIn("watch", destination.lower())

    def test_spa_fallback_excludes_app_executables(self):
        source = APP["rewrites"][-1]["source"]
        self.assertTrue(source.startswith("!"), source)
        fallback = Glob(source)
        for path in APP_EXECUTABLES:
            with self.subTest(path=path):
                self.assertFalse(fallback.matches(path))
        for path in ("/version.json", "/manifest.json", "/pokedex/main.dart.js",
                     "/pokedex/flutter_service_worker.js"):
            with self.subTest(path=path):
                self.assertTrue(fallback.matches(path))

    def test_spa_fallback_keeps_document_and_demo_routes(self):
        fallback = Glob(APP["rewrites"][-1]["source"])
        for path in ("/", "/index.html", "/projects", "/deep/deeplink",
                     "/fr/", "/pt/watch", "/en/watch"):
            with self.subTest(path=path):
                self.assertTrue(fallback.matches(path))
        for demo in DEMO_ROUTES:
            for path in (f"/{demo}/", f"/{demo}/index.html"):
                with self.subTest(path=path):
                    self.assertTrue(fallback.matches(path))

    def test_retired_stream_paths_fall_back_to_the_shell(self):
        fallback = Glob(APP["rewrites"][-1]["source"])
        for path in ("/watch", "/watch/", "/pt/watch", "/en/watch"):
            with self.subTest(path=path):
                self.assertTrue(fallback.matches(path))
        for block in APP.get("headers", []):
            with self.subTest(source=block["source"]):
                self.assertNotIn("watch", block["source"].lower())
        self.assertNotIn("redirects", APP)

    def test_original_request_paths_revalidate(self):
        for path in ("/", "/index.html", "/flutter_bootstrap.js",
                     "/pt/", "/pt/index.html", "/en/", "/en/index.html"):
            with self.subTest(path=path):
                values = headers_for(APP, path).get("cache-control", set())
                self.assertIn(REVALIDATE, values)

    def test_unhashed_app_files_revalidate(self):
        for path in (
            "/main.dart.js",
            "/main.dart.mjs",
            "/main.dart.wasm",
            "/flutter_service_worker.js",
            "/version.json",
            "/manifest.json",
            "/assets/FontManifest.json",
            "/assets/shaders/ink_sparkle.frag",
            "/canvaskit/canvaskit.wasm",
            "/canvaskit/skwasm.js",
            "/icons/Icon-192.png",
            "/favicon.png",
        ):
            with self.subTest(path=path):
                values = headers_for(APP, path).get("cache-control", set())
                self.assertIn(REVALIDATE, values)

    def test_no_app_response_is_cached_without_revalidation(self):
        for block in APP.get("headers", []):
            for header in block["headers"]:
                if header["key"].lower() != "cache-control":
                    continue
                with self.subTest(source=block["source"], value=header["value"]):
                    value = header["value"]
                    self.assertEqual(value, REVALIDATE)
                    self.assertNotIn("immutable", value)
                    self.assertNotRegex(value, r"max-age=[1-9]")

    def test_demo_cache_policy_is_not_changed_by_app_revalidation(self):
        for demo in DEMO_ROUTES:
            for path in (f"/{demo}", f"/{demo}/", f"/{demo}/index.html",
                         f"/{demo}/asset.js"):
                with self.subTest(path=path):
                    self.assertNotIn(
                        REVALIDATE,
                        headers_for(APP, path).get("cache-control", set()),
                    )

    def test_content_hashing_is_not_enabled(self):
        self.assertNotIn("immutable", json.dumps(CONFIG))


class ContentDeliveryTest(unittest.TestCase):
    def test_content_sites_keep_their_public_directories(self):
        for name in ("content", "contentDev"):
            with self.subTest(site=name):
                self.assertEqual(TARGETS[name]["public"], "content")

    def test_anonymous_json_endpoints_keep_their_contract(self):
        for name in ("content", "contentDev"):
            for path in ("/v1/projects.json", "/v2/projects.json", "/v3/projects.json"):
                with self.subTest(site=name, path=path):
                    found = headers_for(TARGETS[name], path)
                    for key, value in CONTENT_HEADERS.items():
                        self.assertIn(value, found.get(key.lower(), set()))

    def test_content_sites_do_not_rewrite_requests(self):
        for name in ("content", "contentDev"):
            with self.subTest(site=name):
                self.assertNotIn("rewrites", TARGETS[name])


class LumiRedirectTest(unittest.TestCase):
    def test_lumi_site_is_an_isolated_public_directory(self):
        self.assertEqual(LUMI["public"], "hosting/redirect")
        self.assertEqual(
            LUMI["ignore"],
            ["firebase.json", "**/.*", "**/node_modules/**"],
        )

    def test_lumi_site_redirects_only_the_root(self):
        redirects = LUMI["redirects"]
        self.assertEqual(len(redirects), 1)
        redirect = redirects[0]
        self.assertEqual(set(redirect), {"source", "destination", "type"})
        self.assertEqual(redirect["source"], "/")
        self.assertEqual(redirect["destination"], LUMI_DESTINATION)
        self.assertEqual(redirect["type"], 302)

    def test_lumi_site_has_no_other_hosting_behaviour(self):
        for key in ("rewrites", "headers", "cleanUrls", "trailingSlash"):
            with self.subTest(key=key):
                self.assertNotIn(key, LUMI)
        for redirect in LUMI["redirects"]:
            for value in (redirect["source"], redirect["destination"]):
                with self.subTest(value=value):
                    self.assertNotIn("*", value)


class DeploymentTargetsTest(unittest.TestCase):
    def test_hosting_targets_map_to_the_existing_sites(self):
        targets = json.loads((ROOT / ".firebaserc").read_text(encoding="utf-8"))["targets"]
        hosting = targets["meifagundesdotcom"]["hosting"]
        self.assertEqual(hosting["app"], ["meifagundesdotcom"])
        self.assertEqual(hosting["content"], ["meifagundesdotcom-content"])
        self.assertEqual(hosting["contentDev"], ["meifagundesdotcom-content-dev"])
        self.assertEqual(hosting["lumi"], ["meifagundesdotcom-lumi"])

    def test_demo_sources_are_present_as_standalone_sites(self):
        for demo in DEMO_ROUTES:
            with self.subTest(demo=demo):
                self.assertTrue((ROOT / "hosting/static" / demo / "index.html").is_file())


if __name__ == "__main__":
    unittest.main()
