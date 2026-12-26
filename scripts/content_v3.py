"""Publication rules and deterministic projections for the authored catalog."""

import json
import re
from pathlib import Path
from urllib.parse import urlsplit

from jsonschema import Draft202012Validator, FormatChecker

from validate_content import ROOT, V1_PATH, V2_PATH, LINK_TYPES, validate_pair


SOURCE = ROOT / "content/v3/projects.json"
SCHEMA = ROOT / "schemas/projects.schema.json"
LANGUAGES = ("pt", "en")
LINK_LABEL_KEYS = {
    "launch": "openProject",
    "download": "downloadProject",
    "source": "viewSource",
    "documentation": "viewProjectDocumentation",
    "article": "readProjectArticle",
    "tests": "viewProjectTests",
}


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def load_link_labels():
    labels = {}
    for language in LANGUAGES:
        path = ROOT / f"lib/l10n/app_{language}.arb"
        messages = read_json(path)
        labels[language] = {}
        for kind, key in LINK_LABEL_KEYS.items():
            value = messages.get(key)
            if not isinstance(value, str) or not value.strip():
                raise ValueError(f"{path.relative_to(ROOT)}: missing or blank {key}")
            labels[language][kind] = value
    return labels


def location(document, path):
    label = str(SOURCE.relative_to(ROOT))
    if len(path) >= 2 and path[0] == "projects" and isinstance(path[1], int):
        project = document["projects"][path[1]]
        if isinstance(project, dict) and isinstance(project.get("id"), str):
            label += f" ({project['id']})"
    field = "".join(f"[{part}]" if isinstance(part, int) else f".{part}" for part in path)
    return f"{label}: {field.lstrip('.') or '$'}"


def validate_url(value, label):
    try:
        url = urlsplit(value)
        if (
            not any(character.isspace() for character in value)
            and "\\" not in value
            and not re.search(r"%(?![0-9A-Fa-f]{2})", value)
            and url.scheme in {"http", "https"}
            and url.hostname
            and url.username is None
            and not url.netloc.endswith(":")
            and (url.port is None or url.port > 0)
        ):
            return
    except ValueError:
        pass
    raise ValueError(f"{label}: expected HTTP(S) URL with host, no credentials and a valid port")


def normalized(text):
    return text.strip().casefold()


def validate_v3(document, schema, labels):
    Draft202012Validator.check_schema(schema)
    checker = FormatChecker()
    if "uri" not in checker.checkers:
        raise ValueError("URI format validation is unavailable; install requirements-content.txt")
    error = next(Draft202012Validator(schema, format_checker=checker).iter_errors(document), None)
    if error:
        raise ValueError(f"{location(document, list(error.absolute_path))}: {error.message}")
    if type(document["schemaVersion"]) is not int:
        raise ValueError(f"{location(document, ['schemaVersion'])}: expected integer 3")

    ids = set()
    previous = None
    for index, project in enumerate(document["projects"]):
        label = location(document, ["projects", index])
        project_id = project["id"]
        if project_id != project_id.strip() or project_id in ids:
            raise ValueError(f"{label}.id: duplicate ID or surrounding whitespace")
        ids.add(project_id)
        priority = project["priority"]
        if type(priority) is not int:
            raise ValueError(f"{label}.priority: expected an integer")
        order = (priority, project_id)
        if previous is not None and order < previous:
            raise ValueError(f"{label}.priority: projects must be ordered by priority then ID")
        previous = order

        pt, en = (project["descriptions"][lang].get("technicalHighlights", []) for lang in LANGUAGES)
        if len(pt) != len(en):
            raise ValueError(f"{label}.descriptions: technicalHighlights must match in PT and EN")

        tags = set()
        for group in ("technologies", "concepts"):
            for tag_index, tag in enumerate(project.get(group, [])):
                key = normalized(tag)
                if key in tags:
                    raise ValueError(f"{label}.{group}[{tag_index}]: duplicate tag {tag!r}")
                tags.add(key)

        validate_url(project["image"]["url"], f"{label}.image.url")
        seen_labels = {lang: set() for lang in LANGUAGES}
        for link_index, link in enumerate(project["links"]):
            link_label = f"{label}.links[{link_index}]"
            validate_url(link["url"], f"{link_label}.url")
            for lang in LANGUAGES:
                effective = link["label"][lang] if "label" in link else labels[lang][link["type"]]
                key = normalized(effective)
                if key in seen_labels[lang]:
                    raise ValueError(f"{link_label}.label.{lang}: ambiguous label {effective!r}")
                seen_labels[lang].add(key)


def legacy_links(links):
    seen = set()
    result = []
    for link in links:
        kind = link["type"]
        if kind in LINK_TYPES and kind not in seen:
            result.append({"type": kind, "url": link["url"]})
            seen.add(kind)
    return result


def project_legacy_catalogs(document):
    v1 = {"schemaVersion": 1, "projects": []}
    v2 = {"schemaVersion": 2, "projects": []}
    for project in document["projects"]:
        identity = {key: project[key] for key in ("id", "priority", "title")}
        descriptions = {
            lang: {key: project["descriptions"][lang][key] for key in ("concept", "implementation")}
            for lang in LANGUAGES
        }
        # validate_v3 already rejects duplicate tags across both groups.
        technologies = project["technologies"] + project.get("concepts", [])
        media = {"imageUrl": project["image"]["url"], "links": legacy_links(project["links"])}
        pt = descriptions["pt"]
        v1["projects"].append({
            **identity, "description": f"{pt['concept']} {pt['implementation']}", **media,
        })
        v2["projects"].append({
            **identity, "descriptions": descriptions, "technologies": technologies, **media,
        })
    return v1, v2


def legacy_outputs():
    document = read_json(SOURCE)
    validate_v3(document, read_json(SCHEMA), load_link_labels())
    v1, v2 = project_legacy_catalogs(document)
    validate_pair(v1, v2)
    return {
        path: (json.dumps(content, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
        for path, content in ((V1_PATH, v1), (V2_PATH, v2))
    }


def check_outputs(outputs):
    for path, expected in outputs.items():
        if path.read_bytes() != expected:
            raise ValueError(f"{path.relative_to(ROOT)} is out of date; run scripts/generate_content.py")
