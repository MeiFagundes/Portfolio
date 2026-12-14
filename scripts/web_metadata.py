#!/usr/bin/env python3
"""Generate and validate the localized portfolio HTML metadata.

The ARB catalogs are the single source of truth for the browser-facing copy.
This module rewrites the managed ``<head>`` entries of the Flutter web shell so
that ``/``, ``/pt/`` and ``/en/`` serve their own language, title, description,
canonical, reciprocal ``hreflang`` and Open Graph card before any script runs.

The same module validates a prepared output directory so that CI fails on a
missing key, a stale or duplicated tag, a broken card reference, a missing
localized file or a preview page that would be indexable.
"""

import html
import json
import re
import shutil
from dataclasses import dataclass
from html.parser import HTMLParser
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_ARB_DIR = ROOT / "lib/l10n"
DEFAULT_OUTPUT = ROOT / "build/web"
DEFAULT_DEMOS = ROOT / "hosting/static"

SITE_ORIGIN = "https://meifagundes.com"
# Flutter asset key of the portrait, mirrored from lib/app/portfolio_content.dart.
FLUTTER_ASSET_KEY = "assets/images/mei.jpg"
# Assets declared under assets/ land beneath assets/ in the web output.
PORTRAIT_OUTPUT = "assets/" + FLUTTER_ASSET_KEY
JPEG_MAGIC = b"\xff\xd8\xff"
DEMO_ROUTES = ("pokedex", "my-quimica-lab", "phaser-poc", "polaris-ai")
LOCALES = ("pt", "en")
CARD_LOCALES = {"pt": "pt_BR", "en": "en_US"}
REQUIRED_MESSAGES = ("appTitle", "siteDescription", "sitePreviewImageAlt")
CONTEXTS = ("production", "preview")
# The metadata copy retired on 2026-12-14 must not return through a stale file.
STALE_CLAIM = "Formada no CEFET-MG e Consultora de Software na Thoughtworks"

_HTML_OPEN = re.compile(r"<html\b([^>]*)>", re.IGNORECASE)
_LANG_ATTR = re.compile(r"\s*\blang\s*=\s*(\"[^\"]*\"|'[^']*'|[^\s>]+)", re.IGNORECASE)
_HEAD_OPEN = re.compile(r"<head\b[^>]*>", re.IGNORECASE)
_HEAD_CLOSE = re.compile(r"</head\s*>", re.IGNORECASE)
_TITLE_CLOSE = re.compile(r"</title\s*>", re.IGNORECASE)


class MetadataError(ValueError):
    """Raised when web metadata cannot be generated or validated."""


@dataclass(frozen=True)
class Page:
    """One generated document: output path, language and clean canonical path."""

    path: str
    locale: str
    canonical: str


PAGES = (
    Page("index.html", "pt", "/"),
    Page("pt/index.html", "pt", "/pt/"),
    Page("en/index.html", "en", "/en/"),
)
# Shared by every entry point so the reciprocal links never drift apart.
HREFLANG = {"pt": "/pt/", "en": "/en/", "x-default": "/"}


def absolute(path):
    """Return the production absolute URL of a clean site path."""
    if not path.startswith("/"):
        raise MetadataError(f"site path must start with '/': {path}")
    return f"{SITE_ORIGIN}{path}"


def check_context(context):
    if context not in CONTEXTS:
        raise MetadataError(
            f"unknown metadata context {context!r}; expected one of {', '.join(CONTEXTS)}"
        )
    return context


def _resolve(path, default):
    candidate = Path(path) if path is not None else Path(default)
    return candidate if candidate.is_absolute() else ROOT / candidate


def _read_catalog(path):
    if not path.is_file():
        raise MetadataError(f"missing ARB catalog: {path}")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        raise MetadataError(f"{path} is not valid JSON: {error}") from error
    if not isinstance(data, dict):
        raise MetadataError(f"{path} must contain a JSON object")
    return {key: value for key, value in data.items() if not key.startswith("@")}


def load_catalogs(arb_dir=DEFAULT_ARB_DIR):
    """Load both catalogs and require the messages the metadata depends on."""
    arb_dir = Path(arb_dir)
    catalogs = {}
    for locale in LOCALES:
        path = arb_dir / f"app_{locale}.arb"
        catalog = _read_catalog(path)
        for key in REQUIRED_MESSAGES:
            value = catalog.get(key)
            if not isinstance(value, str) or not value.strip():
                raise MetadataError(f'{path} is missing a non-empty "{key}" message')
        catalogs[locale] = catalog
    return catalogs


class _DocumentTags(HTMLParser):
    """Read tags with decoded attributes and source spans for in-place edits."""

    def __init__(self, text):
        super().__init__()
        self.tags = []
        self.line_offsets = [0, *(match.end() for match in re.finditer("\n", text))]
        self.feed(text)
        self.close()

    def handle_starttag(self, name, attrs):
        line, column = self.getpos()
        start = self.line_offsets[line - 1] + column
        end = start + len(self.get_starttag_text())
        self.tags.append((start, end, name, {key: value or "" for key, value in attrs}))


def _is_managed(name, attributes):
    if name == "title":
        return True
    if name == "meta":
        if attributes.get("property", "").lower().startswith("og:"):
            return True
        return attributes.get("name", "").lower() in {"description", "robots"}
    if name == "link":
        relations = attributes.get("rel", "").lower().split()
        return "canonical" in relations or "hreflang" in attributes
    return False


def _head_region(text):
    opening, closing = _HEAD_OPEN.search(text), _HEAD_CLOSE.search(text)
    if not opening or not closing or closing.start() < opening.end():
        raise MetadataError("the web shell has no complete <head> section")
    return opening.end(), closing.start()


def _strip_managed_tags(text):
    """Remove every managed tag from the head so regeneration stays idempotent."""
    start, end = _head_region(text)
    removals = []
    for tag_start, tag_end, name, attributes in _DocumentTags(text).tags:
        if tag_start < start or tag_end > end:
            continue
        if not _is_managed(name, attributes):
            continue
        if name == "title":
            closing = _TITLE_CLOSE.search(text, tag_end)
            tag_end = closing.end() if closing else tag_end
        left = tag_start
        while left > start and text[left - 1] in " \t":
            left -= 1
        right = tag_end
        while right < end and text[right] in " \t":
            right += 1
        if right < end and text[right] == "\n":
            right += 1
        elif right + 1 < end and text[right:right + 2] == "\r\n":
            right += 2
        removals.append((left, right))

    if not removals:
        return text
    pieces, cursor = [], 0
    for left, right in removals:
        pieces.append(text[cursor:left])
        cursor = right
    pieces.append(text[cursor:])
    return "".join(pieces)


def _set_html_lang(text, locale):
    match = _HTML_OPEN.search(text)
    if not match:
        raise MetadataError("the web shell has no <html> element")
    rest = " ".join(_LANG_ATTR.sub("", match.group(1)).split())
    opening = f'<html lang="{locale}"' + (f" {rest}" if rest else "") + ">"
    return text[:match.start()] + opening + text[match.end():]


def _attribute(value):
    return html.escape(value, quote=True)


def metadata_lines(page, catalogs, context):
    """Return the managed head lines for one page, without indentation."""
    check_context(context)
    catalog = catalogs[page.locale]
    other = next(locale for locale in LOCALES if locale != page.locale)
    title = catalog["appTitle"]
    description = catalog["siteDescription"]
    canonical = absolute(page.canonical)
    lines = [
        f"<title>{_attribute(title)}</title>",
        f'<meta name="description" content="{_attribute(description)}" />',
    ]
    if context == "preview":
        lines.append('<meta name="robots" content="noindex" />')
    lines.append(f'<link rel="canonical" href="{canonical}" />')
    for language, path in HREFLANG.items():
        lines.append(
            f'<link rel="alternate" hreflang="{language}" href="{absolute(path)}" />'
        )
    lines.extend(
        [
            '<meta property="og:type" content="website" />',
            f'<meta property="og:title" content="{_attribute(title)}" />',
            f'<meta property="og:description" content="{_attribute(description)}" />',
            f'<meta property="og:url" content="{canonical}" />',
            f'<meta property="og:locale" content="{CARD_LOCALES[page.locale]}" />',
            '<meta property="og:locale:alternate" '
            f'content="{CARD_LOCALES[other]}" />',
            '<meta property="og:image" '
            f'content="{absolute("/" + PORTRAIT_OUTPUT)}" />',
            '<meta property="og:image:alt" '
            f'content="{_attribute(catalog["sitePreviewImageAlt"])}" />',
        ]
    )
    return lines


def render_page(shell, page, catalogs, context):
    """Return the shell with its managed head entries replaced for one page."""
    base = _strip_managed_tags(shell)
    head_close = base.lower().index("</head>")
    prefix = base[:head_close].rstrip()
    suffix = base[head_close:]
    block = "\n".join(f"    {line}" for line in metadata_lines(page, catalogs, context))
    rendered = prefix + "\n" + block + "\n  " + suffix
    return _set_html_lang(rendered, page.locale)


def copy_demos(output, demos_dir=DEFAULT_DEMOS):
    """Copy the standalone demos into the prepared output, preserving them."""
    demos_dir = Path(demos_dir)
    if not demos_dir.is_dir():
        raise MetadataError(f"static demo sources were not found: {demos_dir}")
    for source in sorted(demos_dir.iterdir()):
        if source.name == ".DS_Store":
            continue
        destination = Path(output) / source.name
        if source.is_dir():
            shutil.copytree(
                source,
                destination,
                dirs_exist_ok=True,
                ignore=shutil.ignore_patterns(".DS_Store"),
            )
        elif source.is_file():
            shutil.copy2(source, destination)


def prepare(output=DEFAULT_OUTPUT, context=None, arb_dir=DEFAULT_ARB_DIR,
            demos_dir=DEFAULT_DEMOS):
    """Copy the demos into the build, generate the three pages and validate."""
    check_context(context)
    output = _resolve(output, DEFAULT_OUTPUT)
    if not output.is_dir():
        raise MetadataError(f"Flutter web output was not found: {output}")
    shell_path = output / "index.html"
    if not shell_path.is_file():
        raise MetadataError(
            f"Flutter web shell was not found: {shell_path}; build the app first"
        )
    shell = shell_path.read_text(encoding="utf-8")
    catalogs = load_catalogs(_resolve(arb_dir, DEFAULT_ARB_DIR))
    copy_demos(output, _resolve(demos_dir, DEFAULT_DEMOS))
    for page in PAGES:
        target = output / page.path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(
            render_page(shell, page, catalogs, context), encoding="utf-8", newline="\n"
        )
    validate_output(output, context, _resolve(arb_dir, DEFAULT_ARB_DIR))
    return [page.path for page in PAGES]


def _inspect(text):
    """Collect the managed head values of one document."""
    start, end = _head_region(text)
    info = {
        "lang": None,
        "titles": [],
        "descriptions": [],
        "robots": [],
        "canonical": [],
        "hreflang": {},
        "og": {},
        "base": [],
        "manifest": [],
        "scripts": [],
    }
    for tag_start, tag_end, name, attributes in _DocumentTags(text).tags:
        if name == "html":
            info["lang"] = attributes.get("lang")
        if name == "script" and "src" in attributes:
            info["scripts"].append(attributes["src"])
        if tag_start < start or tag_end > end:
            continue
        if name == "title":
            closing = _TITLE_CLOSE.search(text, tag_end)
            value = text[tag_end:closing.start()] if closing else ""
            info["titles"].append(html.unescape(value.strip()))
        elif name == "meta":
            content = attributes.get("content", "")
            meta_name = attributes.get("name", "").lower()
            property_name = attributes.get("property", "").lower()
            if meta_name == "description":
                info["descriptions"].append(content)
            elif meta_name == "robots":
                info["robots"].append(content)
            if property_name.startswith("og:"):
                info["og"].setdefault(property_name, []).append(content)
        elif name == "link":
            relations = attributes.get("rel", "").lower().split()
            if "canonical" in relations:
                info["canonical"].append(attributes.get("href", ""))
            if "manifest" in relations:
                info["manifest"].append(attributes.get("href", ""))
            language = attributes.get("hreflang")
            if language is not None and "alternate" in relations:
                info["hreflang"].setdefault(language.lower(), []).append(
                    attributes.get("href", "")
                )
        elif name == "base":
            info["base"].append(attributes.get("href", ""))
    return info


def _expected(page, catalogs):
    catalog = catalogs[page.locale]
    other = next(locale for locale in LOCALES if locale != page.locale)
    return {
        "lang": page.locale,
        "title": catalog["appTitle"],
        "description": catalog["siteDescription"],
        "canonical": absolute(page.canonical),
        "hreflang": {language: absolute(path) for language, path in HREFLANG.items()},
        "og": {
            "og:type": ["website"],
            "og:title": [catalog["appTitle"]],
            "og:description": [catalog["siteDescription"]],
            "og:url": [absolute(page.canonical)],
            "og:locale": [CARD_LOCALES[page.locale]],
            "og:locale:alternate": [CARD_LOCALES[other]],
            "og:image": [absolute("/" + PORTRAIT_OUTPUT)],
            "og:image:alt": [catalog["sitePreviewImageAlt"]],
        },
    }


def _validate_page(path, page, catalogs, context):
    label = str(page.path)
    problems = []
    text = path.read_text(encoding="utf-8")
    if STALE_CLAIM in text:
        problems.append(f"{label} still contains the retired employment claim")
    info = _inspect(text)
    expected = _expected(page, catalogs)

    if info["lang"] != expected["lang"]:
        problems.append(
            f'{label} has html lang "{info["lang"]}" instead of "{expected["lang"]}"'
        )
    if len(info["titles"]) != 1:
        problems.append(f"{label} has {len(info['titles'])} title elements, expected 1")
    elif info["titles"][0] != expected["title"]:
        problems.append(
            f'{label} title "{info["titles"][0]}" does not match the catalog '
            f'("{expected["title"]}")'
        )
    if len(info["descriptions"]) != 1:
        problems.append(
            f"{label} has {len(info['descriptions'])} descriptions, expected exactly 1"
        )
    elif info["descriptions"][0] != expected["description"]:
        problems.append(
            f"{label} description does not match the {page.locale} siteDescription"
        )

    if context == "preview":
        if info["robots"] != ["noindex"]:
            problems.append(
                f'{label} must declare a single noindex directive in preview, '
                f'found {info["robots"] or "none"}'
            )
    elif any("noindex" in value.lower() for value in info["robots"]):
        problems.append(f"{label} is marked noindex in production")

    if len(info["canonical"]) != 1:
        problems.append(f"{label} has {len(info['canonical'])} canonical links, expected 1")
    elif info["canonical"][0] != expected["canonical"]:
        problems.append(
            f'{label} canonical "{info["canonical"][0]}" is not "{expected["canonical"]}"'
        )

    duplicates = sorted(
        language for language, values in info["hreflang"].items() if len(values) != 1
    )
    if duplicates:
        problems.append(
            f"{label} repeats these hreflang entries: {', '.join(duplicates)}"
        )
    alternates = {language: values[0] for language, values in info["hreflang"].items()
                  if len(values) == 1}
    if alternates != expected["hreflang"]:
        problems.append(
            f"{label} hreflang links are {alternates} instead of {expected['hreflang']}"
        )

    if info["og"] != expected["og"]:
        for name, values in sorted(expected["og"].items()):
            found = info["og"].get(name, [])
            if found != values:
                problems.append(
                    f'{label} {name} is {found or "missing"} instead of {values}'
                )
        extra = sorted(set(info["og"]) - set(expected["og"]))
        if extra:
            problems.append(f"{label} has unexpected card tags: {', '.join(extra)}")

    if info["base"] != ["/"]:
        problems.append(
            f'{label} base href is {info["base"] or "missing"}; shared assets need "/"'
        )
    if info["manifest"] != ["manifest.json"]:
        problems.append(f"{label} must link to the shared manifest.json")
    if info["scripts"].count("flutter_bootstrap.js") != 1:
        problems.append(f"{label} must load the shared flutter_bootstrap.js once")
    return problems


def _validate_manifest(path, catalogs):
    if not path.is_file():
        return [f"missing web manifest: {path}"]
    text = path.read_text(encoding="utf-8")
    problems = []
    if STALE_CLAIM in text:
        problems.append("manifest.json still contains the retired employment claim")
    try:
        data = json.loads(text)
    except json.JSONDecodeError as error:
        return problems + [f"manifest.json is not valid JSON: {error}"]
    if not isinstance(data, dict):
        return problems + ["manifest.json must contain a JSON object"]

    catalog = catalogs["pt"]
    for key in ("name", "short_name"):
        if data.get(key) != "meifagundesdotcom":
            problems.append(f"manifest.json {key} must preserve the installed app name")
    if data.get("description") != catalog["siteDescription"]:
        problems.append(
            "manifest.json description does not match the Portuguese siteDescription"
        )
    if str(data.get("lang", "")).lower().replace("_", "-") != "pt-br":
        problems.append(
            f'manifest.json lang is "{data.get("lang")}"; the static fallback is pt-BR'
        )
    if data.get("start_url") != ".":
        problems.append(
            f'manifest.json start_url is "{data.get("start_url")}" instead of "."'
        )
    icons = data.get("icons")
    if not isinstance(icons, list) or not icons:
        problems.append("manifest.json must declare at least one icon")
    else:
        for icon in icons:
            source = icon.get("src") if isinstance(icon, dict) else None
            if not isinstance(source, str) or not source.strip():
                problems.append("manifest.json has an icon without a src")
            elif not (path.parent / source).is_file():
                problems.append(f"manifest.json icon is missing from the build: {source}")
    return problems


def validate_output(output=DEFAULT_OUTPUT, context=None, arb_dir=DEFAULT_ARB_DIR):
    """Raise ``MetadataError`` listing every problem found in a prepared output."""
    check_context(context)
    output = _resolve(output, DEFAULT_OUTPUT)
    catalogs = load_catalogs(_resolve(arb_dir, DEFAULT_ARB_DIR))
    problems = []

    if not output.is_dir():
        raise MetadataError(f"prepared web output was not found: {output}")
    for required in ("flutter_bootstrap.js", PORTRAIT_OUTPUT):
        if not (output / required).is_file():
            problems.append(f"missing prepared asset: {required}")
    portrait = output / PORTRAIT_OUTPUT
    if portrait.is_file():
        with portrait.open("rb") as handle:
            if handle.read(len(JPEG_MAGIC)) != JPEG_MAGIC:
                problems.append(f"{PORTRAIT_OUTPUT} is not a JPEG image")

    for demo in DEMO_ROUTES:
        if not (output / demo / "index.html").is_file():
            problems.append(f"missing preserved demo page: {demo}/index.html")

    for page in PAGES:
        path = output / page.path
        if not path.is_file():
            problems.append(f"missing localized page: {page.path}")
            continue
        problems.extend(_validate_page(path, page, catalogs, context))

    problems.extend(_validate_manifest(output / "manifest.json", catalogs))

    if problems:
        raise MetadataError(
            f"web metadata validation failed for {output}:"
            + "".join(f"\n  - {problem}" for problem in problems)
        )
    return output
