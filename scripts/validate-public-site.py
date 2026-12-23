#!/usr/bin/env python3
"""Fail when a local link in a static HTML site points to a missing file or anchor."""
from __future__ import annotations

import argparse
from html.parser import HTMLParser
from pathlib import Path
import sys
from urllib.parse import unquote, urlsplit


class LinkParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.links: list[str] = []
        self.anchors: set[str] = set()

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        values = dict(attrs)
        for attribute in ("href", "src"):
            value = values.get(attribute)
            if value:
                self.links.append(value)
        for attribute in ("id", "name"):
            value = values.get(attribute)
            if value:
                self.anchors.add(value)


def parse_html(path: Path) -> LinkParser:
    parser = LinkParser()
    parser.feed(path.read_text(encoding="utf-8"))
    parser.close()
    return parser


def validate_site(root: Path) -> list[str]:
    root = root.resolve()
    if not root.is_dir():
        return [f"site root is not a directory: {root}"]

    html_files = sorted(root.rglob("*.html"))
    if not html_files:
        return [f"no HTML files found under: {root}"]

    parsed = {path: parse_html(path) for path in html_files}
    errors: list[str] = []

    for source, document in parsed.items():
        for raw_url in document.links:
            parts = urlsplit(raw_url.strip())
            if parts.scheme or parts.netloc:
                continue
            if parts.path.startswith("/"):
                relative = unquote(parts.path).lstrip("/")
                # GitHub project Pages URLs include the repository prefix.
                if relative.startswith("Qindral/"):
                    relative = relative[len("Qindral/") :]
                target = (root / relative).resolve()
            elif parts.path:
                target = (source.parent / unquote(parts.path)).resolve()
            else:
                target = source

            try:
                target.relative_to(root)
            except ValueError:
                errors.append(f"{source.relative_to(root)}: {raw_url!r} escapes the site root")
                continue
            if target.is_dir():
                target = target / "index.html"
            if not target.is_file():
                errors.append(f"{source.relative_to(root)}: {raw_url!r} does not resolve to a file")
                continue

            if parts.fragment and target.suffix.lower() == ".html":
                target_document = parsed.get(target)
                if target_document is None:
                    try:
                        target_document = parse_html(target)
                    except (OSError, UnicodeError) as error:
                        errors.append(f"{source.relative_to(root)}: cannot read {raw_url!r}: {error}")
                        continue
                    parsed[target] = target_document
                fragment = unquote(parts.fragment)
                if fragment not in target_document.anchors:
                    errors.append(
                        f"{source.relative_to(root)}: {raw_url!r} targets missing anchor "
                        f"#{fragment} in {target.relative_to(root)}"
                    )

    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("site_root", nargs="?", type=Path, default=Path("."))
    args = parser.parse_args()
    errors = validate_site(args.site_root)
    if errors:
        print("Public site link validation failed:", file=sys.stderr)
        for error in errors:
            print(f" - {error}", file=sys.stderr)
        return 1
    print(f"Public site links are valid ({len(list(args.site_root.rglob('*.html')))} HTML files checked).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
