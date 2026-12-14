"""Generation and validation checks for the localized web metadata.

Every case runs against fixtures or a temporary copy of the checkout: nothing
here builds Flutter, contacts Firebase or writes inside the repository. The
real ``web/index.html`` and ARB catalogs are read so a drift between the shell,
the catalogs, the manifest and the package description fails the suite.
"""

import contextlib
import html
import io
import json
import re
import shutil
import sys
import tempfile
import unittest
from pathlib import Path


SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))

import prepare_web
import validate_web_metadata
import web_metadata as metadata
import workflow_model


ROOT = Path(__file__).resolve().parents[2]
FIXTURES = Path(__file__).resolve().parent / "fixtures"
SHELL_FIXTURE = FIXTURES / "web_shell/index.html"
DEMO_FIXTURES = FIXTURES / "demos"
REAL_SHELL = ROOT / "web/index.html"
REAL_ARB = ROOT / "lib/l10n"
REAL_MANIFEST = ROOT / "web/manifest.json"
PORTRAIT = ROOT / "assets/images/mei.jpg"
ICONS = ("Icon-192.png", "Icon-512.png")


def read_catalog(locale):
    return json.loads((REAL_ARB / f"app_{locale}.arb").read_text(encoding="utf-8"))


def messages(catalog):
    return {key: value for key, value in catalog.items() if not key.startswith("@")}


def write_arb_directory(directory, edits=None, removed=()):
    """Copy the real catalogs into ``directory`` with optional changes."""
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    edits = edits or {}
    for locale in metadata.LOCALES:
        catalog = read_catalog(locale)
        for key in removed:
            catalog.pop(key, None)
        catalog.update(edits.get(locale, {}))
        (directory / f"app_{locale}.arb").write_text(
            json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )
    return directory


def stub_output(directory, shell=None, manifest=None):
    """Create a minimal Flutter-like output directory ready for preparation."""
    output = Path(directory)
    output.mkdir(parents=True, exist_ok=True)
    source = (shell or REAL_SHELL).read_text(encoding="utf-8")
    (output / "index.html").write_text(
        source.replace("$FLUTTER_BASE_HREF", "/"), encoding="utf-8"
    )
    (output / "flutter_bootstrap.js").write_text(
        "// flutter bootstrap fixture\n", encoding="utf-8"
    )
    portrait = output / metadata.PORTRAIT_OUTPUT
    portrait.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(PORTRAIT, portrait)
    icons = output / "icons"
    icons.mkdir(exist_ok=True)
    for icon in ICONS:
        shutil.copy(ROOT / "web/icons" / icon, icons / icon)
    data = manifest if manifest is not None else json.loads(
        REAL_MANIFEST.read_text(encoding="utf-8")
    )
    (output / "manifest.json").write_text(
        json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return output


def manifest_for(catalog):
    data = json.loads(REAL_MANIFEST.read_text(encoding="utf-8"))
    data["description"] = catalog["siteDescription"]
    return data


def prepare(output, context, arb_dir=REAL_ARB):
    return metadata.prepare(output, context, arb_dir=arb_dir, demos_dir=DEMO_FIXTURES)


class PreparedOutputMixin:
    """Prepare one output per test to a temporary directory."""

    context = "production"

    def setUp(self):
        self._directory = tempfile.TemporaryDirectory()
        self.addCleanup(self._directory.cleanup)
        self.root = Path(self._directory.name)
        self.output = stub_output(self.root / "out")
        prepare(self.output, self.context)

    def page(self, path):
        return (self.output / path).read_text(encoding="utf-8")


class ProductionMetadataTest(PreparedOutputMixin, unittest.TestCase):
    def test_the_root_page_is_portuguese(self):
        info = metadata._inspect(self.page("index.html"))
        self.assertEqual(info["lang"], "pt")
        self.assertEqual(info["descriptions"], [messages(read_catalog("pt"))["siteDescription"]])
        self.assertEqual(info["canonical"], ["https://meifagundes.com/"])
        self.assertEqual(info["og"]["og:locale"], ["pt_BR"])

    def test_each_localized_page_uses_its_own_catalog(self):
        for path, locale, canonical in (
            ("pt/index.html", "pt", "https://meifagundes.com/pt/"),
            ("en/index.html", "en", "https://meifagundes.com/en/"),
        ):
            with self.subTest(page=path):
                catalog = messages(read_catalog(locale))
                info = metadata._inspect(self.page(path))
                self.assertEqual(info["lang"], locale)
                self.assertEqual(info["titles"], [catalog["appTitle"]])
                self.assertEqual(info["descriptions"], [catalog["siteDescription"]])
                self.assertEqual(info["canonical"], [canonical])
                self.assertEqual(info["og"]["og:url"], [canonical])
                self.assertEqual(
                    info["og"]["og:locale"], [metadata.CARD_LOCALES[locale]]
                )

    def test_each_entry_has_the_same_reciprocal_alternates(self):
        expected = {
            "pt": "https://meifagundes.com/pt/",
            "en": "https://meifagundes.com/en/",
            "x-default": "https://meifagundes.com/",
        }
        for page in metadata.PAGES:
            with self.subTest(page=page.path):
                info = metadata._inspect(self.page(page.path))
                alternates = {
                    language: values[0] for language, values in info["hreflang"].items()
                }
                self.assertEqual(alternates, expected)

    def test_the_card_matches_the_portrait_and_the_locale(self):
        for locale in metadata.LOCALES:
            path = "index.html" if locale == "pt" else f"{locale}/index.html"
            catalog = messages(read_catalog(locale))
            cards = metadata._inspect(self.page(path))["og"]
            with self.subTest(page=path):
                self.assertEqual(cards["og:type"], ["website"])
                self.assertEqual(cards["og:title"], [catalog["appTitle"]])
                self.assertEqual(cards["og:description"], [catalog["siteDescription"]])
                self.assertEqual(cards["og:image:alt"], [catalog["sitePreviewImageAlt"]])
                self.assertEqual(
                    cards["og:image"],
                    ["https://meifagundes.com/assets/assets/images/mei.jpg"],
                )

    def test_production_is_not_marked_noindex(self):
        for page in metadata.PAGES:
            with self.subTest(page=page.path):
                info = metadata._inspect(self.page(page.path))
                self.assertEqual(info["robots"], [])

    def test_shared_assets_keep_the_root_base(self):
        for page in metadata.PAGES:
            with self.subTest(page=page.path):
                info = metadata._inspect(self.page(page.path))
                self.assertEqual(info["base"], ["/"])

    def test_demos_are_copied_untouched(self):
        for demo in metadata.DEMO_ROUTES:
            with self.subTest(demo=demo):
                source = (DEMO_FIXTURES / demo / "index.html").read_bytes()
                copied = (self.output / demo / "index.html").read_bytes()
                self.assertEqual(copied, source)

    def test_validation_accepts_the_prepared_output(self):
        metadata.validate_output(self.output, "production")

    def test_second_preparation_is_identical(self):
        snapshot = {
            path.relative_to(self.output): path.read_bytes()
            for path in sorted(self.output.rglob("*"))
            if path.is_file()
        }
        prepare(self.output, "production")
        second = {
            path.relative_to(self.output): path.read_bytes()
            for path in sorted(self.output.rglob("*"))
            if path.is_file()
        }
        self.assertEqual(second, snapshot)


class PreviewMetadataTest(PreparedOutputMixin, unittest.TestCase):
    context = "preview"

    def test_every_preview_page_is_noindex(self):
        for page in metadata.PAGES:
            with self.subTest(page=page.path):
                info = metadata._inspect(self.page(page.path))
                self.assertEqual(info["robots"], ["noindex"])

    def test_preview_keeps_production_references(self):
        info = metadata._inspect(self.page("en/index.html"))
        self.assertEqual(info["canonical"], ["https://meifagundes.com/en/"])
        self.assertEqual(
            info["og"]["og:image"],
            ["https://meifagundes.com/assets/assets/images/mei.jpg"],
        )
        self.assertTrue(
            all(
                url.startswith("https://meifagundes.com/")
                for values in info["hreflang"].values()
                for url in values
            )
        )

    def test_validation_distinguishes_preview_from_production(self):
        metadata.validate_output(self.output, "preview")
        with self.assertRaises(metadata.MetadataError) as caught:
            metadata.validate_output(self.output, "production")
        self.assertIn("noindex in production", str(caught.exception))


class ShellNormalizationTest(unittest.TestCase):
    def test_stale_shell_metadata_is_replaced_not_duplicated(self):
        with tempfile.TemporaryDirectory() as directory:
            output = stub_output(Path(directory) / "out", shell=SHELL_FIXTURE)
            prepare(output, "production")
            root = (output / "index.html").read_text(encoding="utf-8")
            info = metadata._inspect(root)
            catalog = messages(read_catalog("pt"))
            self.assertEqual(info["titles"], [catalog["appTitle"]])
            self.assertEqual(info["descriptions"], [catalog["siteDescription"]])
            self.assertEqual(info["og"]["og:url"], ["https://meifagundes.com/"])
            self.assertNotIn("stale", root.lower())
            self.assertNotIn("legacy", root.lower())
            self.assertNotIn("stale-app-name", root)
            self.assertIn(
                '<meta name="apple-mobile-web-app-title" content="meifagundesdotcom" />',
                root,
            )
            metadata.validate_output(output, "production")


class EscapingTest(unittest.TestCase):
    def setUp(self):
        self._directory = tempfile.TemporaryDirectory()
        self.addCleanup(self._directory.cleanup)
        self.root = Path(self._directory.name)

    def test_special_characters_round_trip(self):
        description = 'Mei & "Fagundes" <dev> — Projetos & ideias'
        alt = 'Foto "de perfil" & Mei'
        title = 'Mei & "Fagundes"'
        edits = {
            locale: {
                "appTitle": title,
                "siteDescription": description,
                "sitePreviewImageAlt": alt,
            }
            for locale in metadata.LOCALES
        }
        arb = write_arb_directory(self.root / "arb", edits=edits)
        catalogs = metadata.load_catalogs(arb)
        output = stub_output(
            self.root / "out", manifest=manifest_for(catalogs["pt"])
        )
        prepare(output, "production", arb_dir=arb)

        raw = (output / "en/index.html").read_text(encoding="utf-8")
        self.assertIn("&amp;", raw)
        self.assertIn("&quot;", raw)
        self.assertIn("&lt;dev&gt;", raw)
        self.assertNotIn('content="Mei & "', raw)

        info = metadata._inspect(raw)
        self.assertEqual(info["titles"], [title])
        self.assertEqual(info["descriptions"], [description])
        self.assertEqual(info["og"]["og:image:alt"], [alt])
        self.assertEqual(html.unescape(info["og"]["og:image:alt"][0]), alt)

    def test_a_missing_shell_is_reported(self):
        with self.assertRaises(metadata.MetadataError) as caught:
            prepare(self.root / "absent", "production")
        self.assertIn("Flutter web output was not found", str(caught.exception))

    def test_an_unknown_context_is_rejected(self):
        output = stub_output(self.root / "out")
        with self.assertRaises(metadata.MetadataError) as caught:
            prepare(output, "staging")
        self.assertIn("unknown metadata context", str(caught.exception))


class InvalidCatalogTest(unittest.TestCase):
    def setUp(self):
        self._directory = tempfile.TemporaryDirectory()
        self.addCleanup(self._directory.cleanup)
        self.root = Path(self._directory.name)

    def test_a_missing_message_is_rejected(self):
        arb = write_arb_directory(self.root / "arb", removed=("siteDescription",))
        with self.assertRaises(metadata.MetadataError) as caught:
            metadata.load_catalogs(arb)
        self.assertIn('"siteDescription"', str(caught.exception))

    def test_a_blank_translation_is_rejected(self):
        arb = write_arb_directory(
            self.root / "arb", edits={"en": {"siteDescription": "   "}}
        )
        with self.assertRaises(metadata.MetadataError) as caught:
            metadata.load_catalogs(arb)
        self.assertIn("app_en.arb", str(caught.exception))

    def test_a_missing_catalog_is_rejected(self):
        arb = write_arb_directory(self.root / "arb")
        (arb / "app_en.arb").unlink()
        with self.assertRaises(metadata.MetadataError) as caught:
            metadata.load_catalogs(arb)
        self.assertIn("missing ARB catalog", str(caught.exception))


class InvalidOutputTest(PreparedOutputMixin, unittest.TestCase):
    def prepared_copy(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        target = Path(directory.name) / "out"
        shutil.copytree(self.output, target)
        return target

    def assert_invalid(self, output, fragment, context="production"):
        with self.assertRaises(metadata.MetadataError) as caught:
            metadata.validate_output(output, context)
        self.assertIn(fragment, str(caught.exception))

    def test_a_missing_localized_page_is_rejected(self):
        output = self.prepared_copy()
        (output / "en/index.html").unlink()
        self.assert_invalid(output, "missing localized page: en/index.html")

    def test_a_missing_portrait_is_rejected(self):
        output = self.prepared_copy()
        (output / metadata.PORTRAIT_OUTPUT).unlink()
        self.assert_invalid(output, f"missing prepared asset: {metadata.PORTRAIT_OUTPUT}")

    def test_a_non_jpeg_portrait_is_rejected(self):
        output = self.prepared_copy()
        (output / metadata.PORTRAIT_OUTPUT).write_bytes(b"\x89PNG\r\n\x1a\n")
        self.assert_invalid(output, "is not a JPEG image")

    def test_a_missing_bootstrap_is_rejected(self):
        output = self.prepared_copy()
        (output / "flutter_bootstrap.js").unlink()
        self.assert_invalid(output, "missing prepared asset: flutter_bootstrap.js")

    def test_an_incorrect_bootstrap_reference_is_rejected(self):
        output = self.output
        page = output / "en/index.html"
        source = page.read_text(encoding="utf-8")
        page.write_text(source.replace("flutter_bootstrap.js", "missing.js"), encoding="utf-8")
        self.assert_invalid(output, "must load the shared flutter_bootstrap.js once")

    def test_a_missing_demo_is_rejected(self):
        output = self.prepared_copy()
        (output / "polaris-ai/index.html").unlink()
        self.assert_invalid(output, "missing preserved demo page: polaris-ai/index.html")

    def test_a_duplicate_description_is_rejected(self):
        output = self.prepared_copy()
        page = output / "pt/index.html"
        page.write_text(
            page.read_text(encoding="utf-8").replace(
                "  </head>",
                '    <meta name="description" content="duplicada" />\n  </head>',
                1,
            ),
            encoding="utf-8",
        )
        self.assert_invalid(output, "descriptions, expected exactly 1")

    def test_a_duplicate_title_is_rejected(self):
        output = self.prepared_copy()
        page = output / "index.html"
        page.write_text(
            page.read_text(encoding="utf-8").replace(
                "  </head>", "    <title>Outro</title>\n  </head>", 1
            ),
            encoding="utf-8",
        )
        self.assert_invalid(output, "title elements, expected 1")

    def test_a_mismatched_canonical_is_rejected(self):
        output = self.prepared_copy()
        page = output / "en/index.html"
        page.write_text(
            page.read_text(encoding="utf-8").replace(
                '<link rel="canonical" href="https://meifagundes.com/en/" />',
                '<link rel="canonical" href="https://meifagundes.com/pt/" />',
            ),
            encoding="utf-8",
        )
        self.assert_invalid(output, "canonical")

    def test_a_missing_alternate_is_rejected(self):
        output = self.prepared_copy()
        page = output / "index.html"
        page.write_text(
            page.read_text(encoding="utf-8").replace(
                '    <link rel="alternate" hreflang="en" href="https://meifagundes.com/en/" />\n',
                "",
            ),
            encoding="utf-8",
        )
        self.assert_invalid(output, "hreflang links are")

    def test_a_non_https_card_image_is_rejected(self):
        output = self.prepared_copy()
        page = output / "index.html"
        page.write_text(
            page.read_text(encoding="utf-8").replace(
                'content="https://meifagundes.com/assets/assets/images/mei.jpg"',
                'content="http://meifagundes.com/assets/assets/images/mei.jpg"',
            ),
            encoding="utf-8",
        )
        self.assert_invalid(output, "og:image")

    def test_the_retired_claim_is_rejected(self):
        output = self.prepared_copy()
        page = output / "pt/index.html"
        page.write_text(
            page.read_text(encoding="utf-8").replace(
                "  </head>", f"    <!-- {metadata.STALE_CLAIM} -->\n  </head>", 1
            ),
            encoding="utf-8",
        )
        self.assert_invalid(output, "retired employment claim")

    def test_a_manifest_drift_is_rejected(self):
        output = self.prepared_copy()
        manifest = output / "manifest.json"
        data = json.loads(manifest.read_text(encoding="utf-8"))
        data["description"] = "Outra descrição"
        manifest.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        self.assert_invalid(output, "Portuguese siteDescription")

    def test_a_missing_manifest_is_rejected(self):
        output = self.prepared_copy()
        (output / "manifest.json").unlink()
        self.assert_invalid(output, "missing web manifest")

    def test_noindex_in_production_is_rejected(self):
        output = self.prepared_copy()
        page = output / "pt/index.html"
        page.write_text(
            page.read_text(encoding="utf-8").replace(
                "  </head>", '    <meta name="robots" content="noindex" />\n  </head>', 1
            ),
            encoding="utf-8",
        )
        self.assert_invalid(output, "marked noindex in production")


class CommandLineTest(unittest.TestCase):
    def setUp(self):
        self._directory = tempfile.TemporaryDirectory()
        self.addCleanup(self._directory.cleanup)
        self.root = Path(self._directory.name)

    def run_quietly(self, function, arguments):
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(
            io.StringIO()
        ):
            return function(arguments)

    def assert_exits(self, function, arguments):
        with contextlib.redirect_stderr(io.StringIO()):
            with self.assertRaises(SystemExit):
                function(arguments)

    def test_preparation_requires_an_explicit_context(self):
        self.assert_exits(
            prepare_web.main, ["--output", str(stub_output(self.root / "out"))]
        )

    def test_validation_requires_an_explicit_context(self):
        self.assert_exits(
            validate_web_metadata.main, ["--output", str(self.root / "out")]
        )

    def test_an_unknown_context_is_rejected(self):
        self.assert_exits(
            prepare_web.main, ["--output", str(self.root / "out"), "--context", "live"]
        )

    def test_preparation_reports_a_missing_build(self):
        arguments = [
            "--output", str(self.root / "absent"),
            "--context", "production",
            "--demos-dir", str(DEMO_FIXTURES),
        ]
        self.assertEqual(self.run_quietly(prepare_web.main, arguments), 1)

    def test_preparation_and_validation_succeed_for_a_real_output(self):
        output = stub_output(self.root / "out")
        common = ["--output", str(output), "--arb-dir", str(REAL_ARB)]
        self.assertEqual(
            self.run_quietly(
                prepare_web.main,
                common + ["--context", "preview", "--demos-dir", str(DEMO_FIXTURES)],
            ),
            0,
        )
        self.assertEqual(
            self.run_quietly(
                validate_web_metadata.main, common + ["--context", "preview"]
            ),
            0,
        )
        self.assertEqual(
            self.run_quietly(
                validate_web_metadata.main, common + ["--context", "production"]
            ),
            1,
        )


class RepositorySourceTest(unittest.TestCase):
    def test_the_root_template_is_the_prepared_production_page(self):
        catalogs = metadata.load_catalogs(REAL_ARB)
        rendered = metadata.render_page(
            REAL_SHELL.read_text(encoding="utf-8"), metadata.PAGES[0], catalogs, "production"
        )
        self.assertEqual(rendered, REAL_SHELL.read_text(encoding="utf-8"))

    def test_the_manifest_follows_the_portuguese_catalog(self):
        catalog = messages(read_catalog("pt"))
        data = json.loads(REAL_MANIFEST.read_text(encoding="utf-8"))
        self.assertEqual(data["name"], "meifagundesdotcom")
        self.assertEqual(data["short_name"], "meifagundesdotcom")
        self.assertEqual(data["description"], catalog["siteDescription"])
        self.assertEqual(data["lang"], "pt-BR")
        self.assertEqual(data["start_url"], ".")

    def test_the_package_description_was_replaced(self):
        pubspec = (ROOT / "pubspec.yaml").read_text(encoding="utf-8")
        descriptions = [
            line.split(":", 1)[1].strip().strip('"')
            for line in pubspec.splitlines()
            if line.startswith("description:")
        ]
        self.assertEqual(descriptions, ["Flutter web portfolio for Mei Fagundes."])

    def test_the_retired_claim_is_absent_from_the_metadata_sources(self):
        for path in (REAL_SHELL, REAL_MANIFEST, ROOT / "pubspec.yaml"):
            with self.subTest(path=str(path.relative_to(ROOT))):
                self.assertNotIn(metadata.STALE_CLAIM, path.read_text(encoding="utf-8"))


class WorkflowPreparationTest(unittest.TestCase):
    WORKFLOW = workflow_model.workflow_text()
    VERIFY = workflow_model.job(WORKFLOW, "verify-app")
    CHANGES = workflow_model.job(WORKFLOW, "changes")

    def test_the_context_follows_the_publishing_branch(self):
        value = workflow_model.scalar(self.VERIFY, "PORTFOLIO_METADATA_CONTEXT")
        self.assertIn("refs/heads/master", value)
        self.assertIn("'production'", value)
        self.assertIn("'preview'", value)
        self.assertNotIn("PORTFOLIO_WATCH_URL", value)

    def test_the_wasm_output_is_prepared_and_validated(self):
        prepared = workflow_model.run_script(self.VERIFY, "Prepare web metadata")
        self.assertIn("scripts/prepare_web.py", prepared)
        self.assertIn("--output build/web", prepared)
        self.assertIn('--context "$PORTFOLIO_METADATA_CONTEXT"', prepared)
        validated = workflow_model.run_script(self.VERIFY, "Validate web metadata")
        self.assertIn("scripts/validate_web_metadata.py", validated)
        self.assertIn("--output build/web", validated)
        self.assertIn('--context "$PORTFOLIO_METADATA_CONTEXT"', validated)

    def test_the_javascript_output_is_prepared_and_validated(self):
        script = workflow_model.run_script(
            self.VERIFY, "Prepare and validate JavaScript build metadata"
        )
        self.assertIn("scripts/prepare_web.py", script)
        self.assertIn("scripts/validate_web_metadata.py", script)
        self.assertIn("--output build/web-js", script)
        self.assertIn('--context "$PORTFOLIO_METADATA_CONTEXT"', script)

    def test_preparation_follows_the_flutter_builds(self):
        names = [
            line.strip()[len("- name: "):]
            for line in self.VERIFY
            if line.strip().startswith("- name: ")
        ]
        prepared = names.index("Prepare web metadata")
        self.assertLess(names.index("Build pull request Wasm web app"), prepared)
        self.assertLess(prepared, names.index("Build JavaScript compatibility web app"))
        self.assertLess(
            names.index("Build JavaScript compatibility web app"),
            names.index("Prepare and validate JavaScript build metadata"),
        )

    def test_the_browser_metadata_test_runs_after_the_virtual_machine_tests(self):
        script = workflow_model.run_script(
            self.VERIFY, "Run browser-dependent app tests"
        )
        self.assertEqual(
            script.strip(),
            "flutter test --platform chrome test/app/site_metadata_test.dart",
        )
        lines = [line.strip() for line in self.VERIFY]
        virtual_machine = lines.index("- run: flutter test")
        browser = lines.index("- name: Run browser-dependent app tests")
        first_build = lines.index("- name: Build Wasm web app")
        self.assertLess(virtual_machine, browser)
        self.assertLess(browser, first_build)

    def test_demo_verification_is_retained(self):
        script = workflow_model.run_script(
            self.VERIFY, "Verify static demos are present in the build"
        )
        for demo in metadata.DEMO_ROUTES:
            with self.subTest(demo=demo):
                self.assertIn("build/web/$demo/index.html", script)
        self.assertIn('diff -r -x .DS_Store "hosting/static/$demo" "build/web/$demo"', script)

    def test_metadata_sources_trigger_the_app_checks(self):
        text = "\n".join(self.CHANGES)
        app_filter = re.split(r"\n\s+content:\s*\n", text, maxsplit=1)[0]
        for pattern in ("lib/**", "web/**", "scripts/prepare_web.py",
                        "scripts/web_metadata.py", "scripts/validate_web_metadata.py"):
            with self.subTest(pattern=pattern):
                self.assertIn(f"- '{pattern}'", app_filter)


if __name__ == "__main__":
    unittest.main()
