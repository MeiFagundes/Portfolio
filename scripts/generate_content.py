#!/usr/bin/env python3
"""Regenerate or check the two legacy catalogs from the authored v3 data."""

import argparse
from pathlib import Path
from tempfile import NamedTemporaryFile

from content_v3 import check_outputs, legacy_outputs


def write_outputs(outputs):
    staged = {}
    try:
        for path, payload in outputs.items():
            if path.exists() and path.read_bytes() == payload:
                continue
            with NamedTemporaryFile(dir=path.parent, delete=False) as file:
                staged[path] = Path(file.name)
                file.write(payload)
            staged[path].chmod(0o644)
        for path, temporary in staged.items():
            temporary.replace(path)
    finally:
        for temporary in staged.values():
            temporary.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="check outputs without writing")
    args = parser.parse_args()
    try:
        outputs = legacy_outputs()
        if args.check:
            check_outputs(outputs)
        else:
            write_outputs(outputs)
    except (OSError, ValueError) as error:
        parser.exit(1, f"Content generation failed: {error}\n")


if __name__ == "__main__":
    main()
