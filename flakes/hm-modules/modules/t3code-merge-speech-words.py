#!/usr/bin/env python3
"""Merge T3 Code speechCustomWords from public Nix config and runtime files.

Reads existing ~/.t3/userdata/client-settings.json (if present), replaces only
its `speechCustomWords` key with normalized entries merged from the provided
JSON files, and writes atomically while preserving every other client setting.
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import stat
import sys
import tempfile
import unicodedata
from typing import Any

MAX_ENTRIES = 100
MAX_ALIASES = 8
MAX_WORD_UTF16_UNITS = 50


def normalize_word(value: str) -> str:
    # Match JS trim() + whitespace collapse + NFC normalization (includes BOM U+FEFF).
    collapsed = re.sub(r"[\s\ufeff]+", " ", value).strip()
    return unicodedata.normalize("NFC", collapsed)


def utf16_length(value: str) -> int:
    return len(value.encode("utf-16-le")) // 2


def load_word_file(path: pathlib.Path, *, required: bool) -> list[Any] | None:
    if not path.is_file() or not os.access(path, os.R_OK):
        if required:
            print(
                f"t3code-speech-words: required file is unreadable: {path}",
                file=sys.stderr,
            )
            sys.exit(1)
        print(
            f"t3code-speech-words: skipping unreadable secret file: {path}",
            file=sys.stderr,
        )
        return None

    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        print(
            f"t3code-speech-words: failed to parse {path}: {exc}",
            file=sys.stderr,
        )
        sys.exit(1)

    if not isinstance(raw, list):
        print(
            f"t3code-speech-words: expected JSON array in {path}",
            file=sys.stderr,
        )
        sys.exit(1)

    return raw


def normalize_entries(
    raw_entries: list[tuple[pathlib.Path, int, Any]],
) -> list[dict[str, Any]]:
    seen: set[str] = set()
    result: list[dict[str, Any]] = []

    for source_path, entry_idx, entry in raw_entries:
        if not isinstance(entry, dict):
            print(
                f"t3code-speech-words: invalid entry at {source_path}[{entry_idx}] (expected object)",
                file=sys.stderr,
            )
            sys.exit(1)

        raw_term = entry.get("term")
        raw_aliases = entry.get("aliases", [])
        if (
            not isinstance(raw_term, str)
            or not isinstance(raw_aliases, list)
            or not all(isinstance(a, str) for a in raw_aliases)
        ):
            print(
                f"t3code-speech-words: invalid term/aliases types at {source_path}[{entry_idx}]",
                file=sys.stderr,
            )
            sys.exit(1)

        term = normalize_word(raw_term)
        if not term:
            print(
                f"t3code-speech-words: skipping empty term at {source_path}[{entry_idx}]",
                file=sys.stderr,
            )
            continue
        if utf16_length(term) > MAX_WORD_UTF16_UNITS:
            print(
                f"t3code-speech-words: skipping overlong term (> {MAX_WORD_UTF16_UNITS} UTF-16 units) at {source_path}[{entry_idx}]",
                file=sys.stderr,
            )
            continue

        term_key = term.lower()
        if term_key in seen:
            print(
                f"t3code-speech-words: skipping duplicate term at {source_path}[{entry_idx}]",
                file=sys.stderr,
            )
            continue

        if len(result) >= MAX_ENTRIES:
            print(
                f"t3code-speech-words: reached {MAX_ENTRIES}-entry limit; dropping {source_path}[{entry_idx}]",
                file=sys.stderr,
            )
            continue

        seen.add(term_key)
        aliases: list[str] = []
        for alias_idx, raw_alias in enumerate(raw_aliases):
            alias = normalize_word(raw_alias)
            if not alias or utf16_length(alias) > MAX_WORD_UTF16_UNITS:
                print(
                    f"t3code-speech-words: skipping invalid alias at {source_path}[{entry_idx}].aliases[{alias_idx}]",
                    file=sys.stderr,
                )
                continue
            alias_key = alias.lower()
            if alias_key in seen:
                print(
                    f"t3code-speech-words: skipping duplicate alias at {source_path}[{entry_idx}].aliases[{alias_idx}]",
                    file=sys.stderr,
                )
                continue
            if len(aliases) >= MAX_ALIASES:
                print(
                    f"t3code-speech-words: reached {MAX_ALIASES}-alias limit at {source_path}[{entry_idx}]; dropping remaining aliases",
                    file=sys.stderr,
                )
                break
            seen.add(alias_key)
            aliases.append(alias)

        result.append({"term": term, "aliases": aliases})

    return result


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target", required=True, help="Path to client-settings.json")
    parser.add_argument(
        "--public-file",
        action="append",
        default=[],
        help="Required JSON file containing public speechCustomWords entries",
    )
    parser.add_argument(
        "--secret-file",
        action="append",
        default=[],
        help="Runtime JSON file (e.g. agenix secret) containing private entries",
    )
    parser.add_argument(
        "--mode",
        default=None,
        help="Optional octal permissions for client-settings.json (e.g. 0600)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Report intended changes without modifying the target file",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    target = pathlib.Path(args.target)
    if target.is_symlink():
        target = target.resolve(strict=False)
    mode = int(args.mode, 8) if args.mode is not None else None

    collected: list[tuple[pathlib.Path, int, Any]] = []
    for public_arg in args.public_file:
        path = pathlib.Path(public_arg)
        entries = load_word_file(path, required=True)
        assert entries is not None
        for idx, entry in enumerate(entries):
            collected.append((path, idx, entry))

    missing_secret = False
    for secret_arg in args.secret_file:
        path = pathlib.Path(secret_arg)
        entries = load_word_file(path, required=False)
        if entries is None:
            missing_secret = True
            continue
        for idx, entry in enumerate(entries):
            collected.append((path, idx, entry))

    if missing_secret:
        print(
            f"t3code-speech-words: leaving existing speechCustomWords unchanged at {target} because one or more secret files were unreadable.",
            file=sys.stderr,
        )
        return 0

    merged = normalize_entries(collected)

    if args.dry_run:
        print(f"Would update {target} with {len(merged)} speechCustomWords entries")
        return 0

    existing: dict[str, Any] = {}
    if target.exists():
        raw_text = target.read_text(encoding="utf-8")
        if raw_text.strip():
            try:
                parsed = json.loads(raw_text)
            except json.JSONDecodeError as exc:
                print(
                    f"t3code-speech-words: could not parse existing {target}; refusing to overwrite: {exc}",
                    file=sys.stderr,
                )
                return 1
            if not isinstance(parsed, dict):
                print(
                    f"t3code-speech-words: expected JSON object in {target}; refusing to overwrite.",
                    file=sys.stderr,
                )
                return 1
            existing = parsed

    if "settings" in existing:
        if not isinstance(existing["settings"], dict):
            print(
                f"t3code-speech-words: expected JSON object at .settings in {target}; refusing to overwrite.",
                file=sys.stderr,
            )
            return 1
        updated = dict(existing)
        settings_obj = dict(existing["settings"])
        updated["settings"] = settings_obj
    else:
        updated = dict(existing)
        settings_obj = updated

    if target.exists() and settings_obj.get("speechCustomWords") == merged:
        if mode is not None and stat.S_IMODE(target.stat().st_mode) != mode:
            os.chmod(target, mode)
        return 0

    settings_obj["speechCustomWords"] = merged
    rendered = json.dumps(updated, indent=2, ensure_ascii=False) + "\n"

    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{target.name}.", dir=str(target.parent)
    )
    tmp_path = pathlib.Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(rendered)
        if mode is not None:
            os.chmod(tmp_path, mode)
        elif target.exists():
            os.chmod(tmp_path, stat.S_IMODE(target.stat().st_mode))
        os.replace(tmp_path, target)
    except Exception:
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass
        raise

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
