import copy
from email.message import Message
from io import BytesIO
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch


SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
try:
    import content_v3 as catalog
    import generate_content
    import verify_hosted_content as hosting
finally:
    sys.path.pop(0)


class ContentV3Test(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.schema = catalog.read_json(catalog.SCHEMA)
        cls.labels = catalog.load_link_labels()
        cls.document = catalog.read_json(catalog.SOURCE)

    def setUp(self):
        self.project = {
            "id": "example",
            "title": "Example",
            "priority": 0,
            "descriptions": {
                "pt": {"concept": "Propósito.", "implementation": "Implementação."},
                "en": {"concept": "Purpose.", "implementation": "Implementation."},
            },
            "technologies": [],
            "image": {"url": "https://example.test/image.png"},
            "links": [],
        }
        self.minimal = {"schemaVersion": 3, "projects": [self.project]}

    def check(self, document):
        catalog.validate_v3(document, self.schema, self.labels)

    def test_catalog_and_minimum_are_valid(self):
        self.check(self.document)
        self.check(self.minimal)

    def test_rejects_invalid_structure_and_values(self):
        for fields, path in [
            ({"context": {"type": "personal", "date": "2026"}}, "context"),
            ({"title": " \t"}, "title"),
            ({"id": " example"}, "id"),
            ({"priority": True}, "priority"),
            ({"priority": 1.0}, "priority"),
            ({"platforms": ["unknown"]}, "platforms"),
            ({"image": {"url": "https://example.test/%oops"}}, "image.url"),
            ({"image": {"url": "https://example.test:99999/image"}}, "image.url"),
            ({"links": [{"type": "unknown", "url": "https://example.test"}]}, "links"),
            ({"technologies": ["Dart"], "concepts": [" dart "]}, "concepts"),
            ({"extra": True}, "projects"),
        ]:
            with self.subTest(fields=fields), self.assertRaisesRegex(ValueError, path):
                self.check({"schemaVersion": 3, "projects": [{**self.project, **fields}]})
        for version in (2, 3.0, True):
            with self.subTest(version=version), self.assertRaisesRegex(ValueError, "schemaVersion"):
                self.check({**self.minimal, "schemaVersion": version})
        for projects, path in [
            ([self.project, self.project | {"title": "Other"}], r"projects\[1\].id"),
            ([self.project, self.project | {"id": "a"}], r"projects\[1\].priority"),
        ]:
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, path):
                self.check({**self.minimal, "projects": projects})

    def test_uri_format_cannot_be_disabled(self):
        class NoUriChecker:
            checkers = {}

        with patch.object(catalog, "FormatChecker", NoUriChecker):
            with self.assertRaisesRegex(ValueError, "URI format validation is unavailable"):
                self.check(self.minimal)

    def test_highlights_are_optional_only_as_a_pair(self):
        descriptions = self.project["descriptions"]
        descriptions["pt"]["technicalHighlights"] = ["Um."]
        with self.assertRaisesRegex(ValueError, "technicalHighlights"):
            self.check(self.minimal)
        for english in ([], ["One.", "Two."], ["1", "2", "3", "4", "5"]):
            descriptions["en"]["technicalHighlights"] = english
            with self.subTest(english=english), self.assertRaisesRegex(ValueError, "technicalHighlights"):
                self.check(self.minimal)
        descriptions["en"]["technicalHighlights"] = ["One."]
        self.check(self.minimal)

    def test_default_labels_and_conflicts_in_either_language(self):
        self.project["links"] = [
            {"type": kind, "url": f"https://example.test/{kind}"}
            for kind in catalog.LINK_LABEL_KEYS
        ]
        self.check(self.minimal)
        for language in catalog.LANGUAGES:
            label = {"pt": "Outro", "en": "Other"}
            label[language] = f" {self.labels[language]['tests'].upper()} "
            self.project["links"][-2]["label"] = label
            with self.subTest(language=language), self.assertRaisesRegex(ValueError, f"label.{language}"):
                self.check(self.minimal)

    def test_projection_retains_only_first_legacy_action_per_type(self):
        self.project["links"] = [
            {"type": "tests", "url": "https://example.test/tests"},
            {"type": "source", "url": "https://example.test/a", "label": {"pt": "A", "en": "A"}},
            {"type": "source", "url": "https://example.test/b", "label": {"pt": "B", "en": "B"}},
            {"type": "launch", "url": "https://example.test/demo"},
        ]
        self.project["technologies"] = ["Dart"]
        self.project["concepts"] = ["MVVM"]
        self.check(self.minimal)
        legacy, bilingual = catalog.project_legacy_catalogs(self.minimal)
        for result in (legacy, bilingual):
            self.assertEqual(result["projects"][0]["links"], [
                {"type": "source", "url": "https://example.test/a"},
                {"type": "launch", "url": "https://example.test/demo"},
            ])
        self.assertEqual(legacy["projects"][0]["description"], "Propósito. Implementação.")
        self.assertEqual(bilingual["projects"][0]["technologies"], ["Dart", "MVVM"])
        document = copy.deepcopy(self.minimal)
        document["projects"][0]["links"] = self.project["links"][:1]
        self.assertEqual(catalog.project_legacy_catalogs(document)[1]["projects"][0]["links"], [])

    def test_generation_is_deterministic_and_check_does_not_write(self):
        outputs = catalog.legacy_outputs()
        self.assertEqual(catalog.legacy_outputs(), outputs)
        catalog.check_outputs(outputs)
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            path = root / "projects.json"
            path.write_bytes(b"stale")
            with patch.object(catalog, "ROOT", root):
                with self.assertRaisesRegex(ValueError, "out of date"):
                    catalog.check_outputs({path: b"expected"})
            self.assertEqual(path.read_bytes(), b"stale")
            generate_content.write_outputs({path: b"expected"})
            self.assertEqual(path.read_bytes(), b"expected")

    def test_hosting_inventory_contains_only_three_catalogs(self):
        self.assertEqual(set(hosting.expected_catalogs(hosting.CONTENT)), hosting.PATHS)
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for filename in hosting.PATHS:
                path = root / filename
                path.parent.mkdir()
                path.write_text("{}")
            (root / "draft.json").write_text("{}")
            with self.assertRaisesRegex(ValueError, "draft.json"):
                hosting.expected_catalogs(root)

    def test_live_verification_rejects_wrong_url_headers_or_data(self):
        url = "https://meifagundesdotcom-content-dev.web.app/v3/projects.json"
        expected = {"schemaVersion": 3}
        for scenario, error in (
            ("expected", None),
            ("redirect", "same URL"),
            ("stale", "differs"),
            ("mime", "charset"),
            ("cors", "CORS"),
            ("cache", "Cache-Control"),
        ):
            with self.subTest(scenario=scenario):
                response = BytesIO(b'{"schemaVersion": 2}' if scenario == "stale" else b'{"schemaVersion": 3}')
                response.status = 200
                response.url = url.replace("-dev", "") if scenario == "redirect" else url
                response.headers = Message()
                response.headers["Content-Type"] = "text/html" if scenario == "mime" else "application/json; charset=utf-8"
                response.headers["Access-Control-Allow-Origin"] = "null" if scenario == "cors" else "*"
                response.headers["Cache-Control"] = "private" if scenario == "cache" else "public, max-age=60, s-maxage=60"
                if error is None:
                    hosting.check_response(url, response, expected)
                else:
                    with self.assertRaisesRegex(ValueError, error):
                        hosting.check_response(url, response, expected)
