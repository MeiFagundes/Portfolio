#!/usr/bin/env python3
"""Check the exact content files before deploy and the live releases after it."""

import argparse
import json
from pathlib import Path
import time
from urllib.error import URLError
from urllib.request import urlopen


CONTENT = Path(__file__).resolve().parents[1] / "content"
PATHS = {f"v{version}/projects.json" for version in (1, 2, 3)}
HOSTS = {
    "develop": "meifagundesdotcom-content-dev.web.app",
    "master": "meifagundesdotcom-content.web.app",
}


def expected_catalogs(root):
    files = set()
    for path in root.rglob("*"):
        relative = path.relative_to(root)
        if any(part.startswith(".") for part in relative.parts):
            continue
        if path.is_symlink():
            raise ValueError(f"Unexpected symlink in content: {relative}")
        if path.is_file():
            files.add(relative.as_posix())
    if files != PATHS:
        raise ValueError(f"Content files differ from Hosting inventory: {sorted(files ^ PATHS)}")
    return {path: json.loads((root / path).read_bytes()) for path in sorted(PATHS)}


def check_response(url, response, expected):
    if response.status != 200 or response.url != url:
        raise ValueError(f"{url}: expected HTTP 200 at the same URL")
    headers = response.headers
    if headers.get_content_type() != "application/json" or headers.get_content_charset() != "utf-8":
        raise ValueError(f"{url}: expected application/json; charset=utf-8")
    if headers.get("Access-Control-Allow-Origin") != "*":
        raise ValueError(f"{url}: missing public CORS header")
    cache = {directive.strip().lower() for directive in headers.get("Cache-Control", "").split(",")}
    if cache != {"public", "max-age=60", "s-maxage=60"}:
        raise ValueError(f"{url}: unexpected Cache-Control")
    if json.dumps(json.load(response), sort_keys=True) != json.dumps(expected, sort_keys=True):
        raise ValueError(f"{url}: JSON differs from the release checkout")


def check_hosting(host, catalogs):
    deadline = time.monotonic() + 120
    while True:
        try:
            for path, expected in catalogs.items():
                url = f"https://{host}/{path}"
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    raise TimeoutError(f"{url}: verification deadline exceeded")
                with urlopen(url, timeout=min(5, remaining)) as response:
                    check_response(url, response, expected)
            return
        except (ValueError, URLError, TimeoutError) as error:
            if time.monotonic() + 3 >= deadline:
                raise ValueError(f"Hosted content verification failed: {error}") from error
            time.sleep(3)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--branch", choices=HOSTS, help="also verify the branch's public endpoint")
    args = parser.parse_args()
    try:
        catalogs = expected_catalogs(CONTENT)
        if args.branch:
            check_hosting(HOSTS[args.branch], catalogs)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
    print(f"Verified {len(catalogs)} catalogs for {args.branch or 'local Hosting inventory'}.")


if __name__ == "__main__":
    main()
