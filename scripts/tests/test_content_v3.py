import copy
from email.message import Message
from io import BytesIO
import json
from pathlib import Path
from urllib.error import URLError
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
        for url in (
            "https://example.test\\path",
            "https://example.test/%oops",
            "https://user:pass@example.test",
            "https://example.test:",
            "https://example.test:0/",
            "https://example.test:99999/",
            "https://example.test/a b",
            "ftp://example.test",
        ):
            with self.subTest(url=url), self.assertRaisesRegex(ValueError, "URL"):
                catalog.validate_url(url, "url")
        catalog.validate_url("http://example.test:8080/a?b=c#d", "url")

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

    def test_hosted_content_failure_is_reported_within_the_deadline(self):
        with (
            patch.object(hosting, "urlopen", side_effect=URLError("offline")),
            patch.object(hosting.time, "sleep"),
            patch.object(hosting.time, "monotonic", side_effect=[0, 0, 200]),
        ):
            with self.assertRaisesRegex(ValueError, "verification failed:.*offline"):
                hosting.check_hosting("content.example.test", {"v3/projects.json": {}})

    def test_hosting_verification_requests_the_three_paths_on_each_host(self):
        self.assertEqual(
            hosting.HOSTS,
            {
                "develop": "meifagundesdotcom-content-dev.web.app",
                "master": "meifagundesdotcom-content.web.app",
            },
        )
        catalogs = {path: {"schemaVersion": int(path[1])} for path in sorted(hosting.PATHS)}
        for branch, host in hosting.HOSTS.items():
            with self.subTest(branch=branch):
                requested = []

                def respond(url, timeout):
                    requested.append(url)
                    path = url.split(f"https://{host}/", 1)[1]
                    response = _FakeResponse(url, catalogs[path])
                    return response

                with patch.object(hosting, "urlopen", side_effect=respond):
                    hosting.check_hosting(host, catalogs)
                self.assertEqual(
                    requested,
                    [f"https://{host}/{path}" for path in sorted(hosting.PATHS)],
                )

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

    def test_arb_link_labels_are_complete_and_paired(self):
        self.assertEqual(
            catalog.LINK_LABEL_KEYS,
            {
                "launch": "openProject",
                "download": "downloadProject",
                "source": "viewSource",
                "documentation": "viewProjectDocumentation",
                "article": "readProjectArticle",
                "tests": "viewProjectTests",
            },
        )
        catalogs = {
            language: catalog.read_json(catalog.ROOT / f"lib/l10n/app_{language}.arb")
            for language in catalog.LANGUAGES
        }
        for language, messages in catalogs.items():
            for key in catalog.LINK_LABEL_KEYS.values():
                with self.subTest(language=language, key=key):
                    self.assertTrue(messages.get(key, "").strip())
        self.assertEqual(
            {key for key in catalogs["pt"] if not key.startswith("@")},
            {key for key in catalogs["en"] if not key.startswith("@")},
        )

    def test_generated_outputs_match_independent_legacy_links_and_readers(self):
        outputs = catalog.legacy_outputs()
        for version, path in ((1, catalog.V1_PATH), (2, catalog.V2_PATH)):
            content = json.loads(outputs[path])
            for project in content["projects"]:
                with self.subTest(version=version, project=project["id"]):
                    self.assertEqual(
                        [(link["type"], link["url"]) for link in project["links"]],
                        EXPECTED_LEGACY_LINKS[project["id"]],
                    )
        _strict_read_v1(outputs[catalog.V1_PATH])
        _strict_read_v2(outputs[catalog.V2_PATH])


class _FakeResponse(BytesIO):
    def __init__(self, url, payload):
        super().__init__(json.dumps(payload).encode())
        self.status = 200
        self.url = url
        self.headers = Message()
        self.headers["Content-Type"] = "application/json; charset=utf-8"
        self.headers["Access-Control-Allow-Origin"] = "*"
        self.headers["Cache-Control"] = "public, max-age=60, s-maxage=60"

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()


EXPECTED_LEGACY_LINKS = {
    "Portfolio": [
        ("source", "https://github.com/MeiFagundes/Portfolio"),
    ],
    "Pokedex-Flutter": [
        ("launch", "https://meifagundes.com/pokedex/"),
        ("source", "https://github.com/MeiFagundes/Pokedex"),
    ],
    "MeiScoopBucket": [
        ("source", "https://github.com/MeiFagundes/MeiScoopBucket"),
    ],
    "MyQuimicaLab": [
        ("launch", "https://meifagundes.com/my-quimica-lab/"),
        ("source", "https://github.com/MyQuimicaLab/MyQuimicaLab.github.io"),
    ],
    "PolarisAI": [
        ("launch", "https://meifagundes.com/polaris-ai/"),
        ("source", "https://github.com/MeiFagundes/PolarisAI"),
    ],
    "Starlight": [
        ("source", "https://github.com/MeiFagundes/StarlightAI"),
    ],
    "Sqrt8086": [
        ("source", "https://github.com/MeiFagundes/Sqrt8086"),
    ],
    "ListDeclutteringTool": [
        ("source", "https://github.com/MeiFagundes/ListDeclutteringTool"),
    ],
}


def _strict_read_v1(payload):
    content = json.loads(payload)
    assert set(content) == {"schemaVersion", "projects"} and content["schemaVersion"] == 1
    for project in content["projects"]:
        assert set(project) == {"id", "priority", "title", "description", "imageUrl", "links"}
        assert all(isinstance(project[field], str) and project[field].strip()
                   for field in ("id", "title", "description"))
        assert type(project["priority"]) is int
        assert set(project["links"][0]) == {"type", "url"} if project["links"] else True
        for link in project["links"]:
            assert set(link) == {"type", "url"}
            assert link["type"] in {"launch", "download", "source"}


def _strict_read_v2(payload):
    content = json.loads(payload)
    assert set(content) == {"schemaVersion", "projects"} and content["schemaVersion"] == 2
    for project in content["projects"]:
        assert set(project) == {
            "id", "priority", "title", "descriptions", "technologies", "imageUrl", "links",
        }
        assert set(project["descriptions"]) == {"pt", "en"}
        for paragraphs in project["descriptions"].values():
            assert set(paragraphs) == {"concept", "implementation"}
            assert all(isinstance(text, str) and text.strip() for text in paragraphs.values())
        tags = project["technologies"]
        assert isinstance(tags, list) and all(isinstance(tag, str) and tag.strip() for tag in tags)
        assert len({tag.strip().casefold() for tag in tags}) == len(tags)
        for link in project["links"]:
            assert set(link) == {"type", "url"}
            assert link["type"] in {"launch", "download", "source"}
