#!/usr/bin/env python3
"""Validate a prepared Flutter web output against the ARB catalogs.

Checks the three localized documents and the web manifest for missing or stale
tags, duplicated metadata, mismatched canonical/alternate links, broken card
references, missing localized files and the wrong indexing directive for the
selected publishing context. It reads local files only: no network, no deploy.
"""

import argparse
import sys
from pathlib import Path

import web_metadata


ROOT = Path(__file__).resolve().parents[1]


def parse_arguments(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--output", default="build/web", help="prepared web output directory")
    parser.add_argument(
        "--context",
        required=True,
        choices=web_metadata.CONTEXTS,
        help="publishing context the output was prepared for",
    )
    parser.add_argument(
        "--arb-dir",
        default=str(web_metadata.DEFAULT_ARB_DIR),
        help="directory holding app_pt.arb and app_en.arb",
    )
    return parser.parse_args(argv)


def main(argv=None):
    arguments = parse_arguments(argv)
    output = Path(arguments.output)
    if not output.is_absolute():
        output = ROOT / output
    try:
        web_metadata.validate_output(
            output, arguments.context, arb_dir=Path(arguments.arb_dir)
        )
    except web_metadata.MetadataError as error:
        print(error, file=sys.stderr)
        return 1
    print(
        f"Validated {arguments.context} web metadata in {output}: "
        f"{', '.join(page.path for page in web_metadata.PAGES)}, manifest.json "
        f"and {len(web_metadata.DEMO_ROUTES)} demos"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
