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
MAX_WORD_LEN = 50
NIX_STORE_PREFIX = "/nix/store/"


def normalize_word(value: str) -> str:
    return unicodedata.normalize("NFC", re.sub(r"\s+", " ", value).strip())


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


def normalize_entries(raw_entries: list[tuple[pathlib.Path, Any]]) -> list[dict[str, Any]]:
    seen: set[str] = set()
    result: list[dict[str, Any]] = []

    for source_path, entry in raw_entries:
        if isinstance(entry, str):
            raw_term = entry
            raw_aliases: list[Any] = []
        elif isinstance(entry, dict):
            raw_term = entry.get("term")
            raw_aliases = entry.get("aliases", [])
        else:
            print(
                f"t3code-speech-words: invalid entry in {source_path} (expected string or object)",
                file=sys.stderr,
            )
            sys.exit(1)

        if not isinstance(raw_term, str) or not isinstance(raw_aliases, list) or not all(
            isinstance(a, str) for a in raw_aliases
        ):
            print(
                f"t3code-speech-words: invalid term/aliases types in {source_path}",
                file=sys.stderr,
            )
            sys.exit(1)

        term = normalize_word(raw_term)
        if not term:
            print(
                f"t3code-speech-words: skipping empty term in {source_path}",
                file=sys.stderr,
            )
            continue
        if len(term) > MAX_WORD_LEN:
            print(
                f"t3code-speech-words: skipping term longer than {MAX_WORD_LEN} chars in {source_path}: {term!r}",
                file=sys.stderr,
            )
            continue

        term_key = term.lower()
        if term_key in seen:
            print(
                f"t3code-speech-words: skipping duplicate term {term!r} from {source_path}",
                file=sys.stderr,
            )
            continue

        if len(result) >= MAX_ENTRIES:
            print(
                f"t3code-speech-words: reached {MAX_ENTRIES}-entry limit; dropping {term!r} from {source_path}",
                file=sys.stderr,
            )
            continue

        seen.add(term_key)
        aliases: list[str] = []
        for raw_alias in raw_aliases:
            alias = normalize_word(raw_alias)
            if not alias or len(alias) > MAX_WORD_LEN:
                print(
                    f"t3code-speech-words: skipping invalid alias {raw_alias!r} for {term!r} in {source_path}",
                    file=sys.stderr,
                )
                continue
            alias_key = alias.lower()
            if alias_key in seen:
                print(
                    f"t3code-speech-words: skipping duplicate alias {alias!r} for {term!r} in {source_path}",
                    file=sys.stderr,
                )
                continue
            if len(aliases) >= MAX_ALIASES:
                print(
                    f"t3code-speech-words: reached {MAX_ALIASES}-alias limit for {term!r}; dropping {alias!r}",
                    file=sys.stderr,
                )
                break
            seen.add(alias_key)
            aliases.append(alias)

        result.append({"term": term, "aliases": aliases})

    return result


def resolve_target(target_arg: str) -> pathlib.Path:
    display_path = pathlib.Path(target_arg)
    if display_path.is_symlink():
        resolved = display_path.resolve(strict=False)
    else:
        resolved = display_path
    if str(resolved).startswith(NIX_STORE_PREFIX):
        print(
            f"t3code-speech-words: target '{display_path}' resolves into the Nix store; refusing to replace it.",
            file=sys.stderr,
        )
        sys.exit(1)
    return resolved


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
    target = resolve_target(args.target)
    mode = int(args.mode, 8) if args.mode is not None else None

    collected: list[tuple[pathlib.Path, Any]] = []
    for public_arg in args.public_file:
        path = pathlib.Path(public_arg)
        entries = load_word_file(path, required=True)
        assert entries is not None
        for entry in entries:
            collected.append((path, entry))

    missing_secret = False
    for secret_arg in args.secret_file:
        path = pathlib.Path(secret_arg)
        entries = load_word_file(path, required=False)
        if entries is None:
            missing_secret = True
            continue
        for entry in entries:
            collected.append((path, entry))

    if missing_secret:
        print(
            f"t3code-speech-words: leaving {target} unchanged because one or more secret files were unreadable.",
            file=sys.stderr,
        )
        return 0

    merged = normalize_entries(collected)

    if args.dry_run:
        print(
            f"Would update {target} with {len(merged)} speechCustomWords entries"
        )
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

    if target.exists() and existing.get("speechCustomWords") == merged:
        if mode is not None:
            current_mode = stat.S_IMODE(target.stat().st_mode)
            if current_mode != mode:
                os.chmod(target, mode)
        return 0

    updated = dict(existing)
    updated["speechCustomWords"] = merged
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
