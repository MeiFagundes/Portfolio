#!/usr/bin/env python3
"""Prepare the Flutter web output for deployment.

Copies the standalone demos, then generates ``/``, ``/pt/`` and ``/en/`` with
their own language, title, description, canonical, ``hreflang`` and Open Graph
card from the ARB catalogs. The ``--context`` flag is required: ``preview``
marks the three pages ``noindex``, and ``production`` guarantees they are not.
"""

import argparse
import sys
from pathlib import Path

import web_metadata


ROOT = Path(__file__).resolve().parents[1]


def parse_arguments(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--output", default="build/web", help="Flutter web output directory")
    parser.add_argument(
        "--context",
        required=True,
        choices=web_metadata.CONTEXTS,
        help="publishing context: preview adds noindex, production must not",
    )
    parser.add_argument(
        "--arb-dir",
        default=str(web_metadata.DEFAULT_ARB_DIR),
        help="directory holding app_pt.arb and app_en.arb",
    )
    parser.add_argument(
        "--demos-dir",
        default=str(web_metadata.DEFAULT_DEMOS),
        help="directory holding the standalone demos to copy",
    )
    return parser.parse_args(argv)


def main(argv=None):
    arguments = parse_arguments(argv)
    output = Path(arguments.output)
    if not output.is_absolute():
        output = ROOT / output
    try:
        pages = web_metadata.prepare(
            output,
            arguments.context,
            arb_dir=Path(arguments.arb_dir),
            demos_dir=Path(arguments.demos_dir),
        )
    except web_metadata.MetadataError as error:
        print(error, file=sys.stderr)
        return 1
    print(
        f"Prepared {arguments.context} web metadata in {output}: "
        f"{', '.join(pages)} and {len(web_metadata.DEMO_ROUTES)} demos"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
