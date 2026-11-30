"""Resolve Sure teammates' GitHub and Slack identities from the local Phonebook."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


DATA_SOURCE = "054ff08b-58c0-46d3-b78d-f2ac2cd351d5"
NAME_PUNCTUATION = "()[]{},.\"'“”‘’"
IDENTITY_PATTERNS = {
    "github": re.compile(r"(?=.{1,39}$)[a-zA-Z0-9]+(?:-[a-zA-Z0-9]+)*"),
    "slack_id": re.compile(r"[UW][A-Z0-9]+"),
    "slack_handle": re.compile(r"@[a-zA-Z0-9._-]+"),
}


def valid_identity(field, value):
    return isinstance(value, str) and IDENTITY_PATTERNS[field].fullmatch(value) is not None


def property_text(properties, name, kind):
    return "".join(part["plain_text"] for part in properties[name][kind]).strip()


def refresh(path):
    command = [
        "ntn", "api", f"/v1/data_sources/{DATA_SOURCE}/query",
        # Notion expects property IDs for Name, Github, Slack ID, and Slack Mention.
        "filter_properties==title", "filter_properties==Lffh",
        "filter_properties==%7BTV%40", "filter_properties==ZZ%3Au",
    ]
    request = {"page_size": 100, "result_type": "page"}
    people = []
    seen_cursors = set()
    try:
        while True:
            response = subprocess.run(
                [*command, "--data", json.dumps(request)],
                stdin=subprocess.DEVNULL, capture_output=True, check=True, timeout=30,
            )
            page = json.loads(response.stdout)
            for row in page["results"]:
                properties = row["properties"]
                name = property_text(properties, "Name", "title")
                if name:
                    identities = {
                        "github": property_text(properties, "Github", "rich_text").removeprefix("@"),
                        "slack_id": property_text(properties, "Slack ID", "rich_text"),
                        "slack_handle": property_text(properties, "Slack Mention", "rich_text"),
                    }
                    values = [
                        identities[field] if valid_identity(field, identities[field]) else None
                        for field in IDENTITY_PATTERNS
                    ]
                    people.append([" ".join(name.split()), *values])
            if page["has_more"] is False:
                break
            cursor = page["next_cursor"]
            if page["has_more"] is not True or not cursor or cursor in seen_cursors:
                raise ValueError("invalid pagination")
            seen_cursors.add(cursor)
            request["start_cursor"] = cursor
    except subprocess.CalledProcessError as error:
        status = re.search(rb"Public API request failed \(([0-9]{3})\b", error.stderr)
        detail = f"HTTP {status[1].decode()}" if status else f"ntn exit {error.returncode}"
        raise ValueError(
            f"Notion query failed ({detail}). Check `ntn whoami` and access to the Company Phonebook."
        ) from error
    except subprocess.TimeoutExpired as error:
        raise ValueError("Notion query timed out. Retry `sure-people --refresh`.") from error
    except FileNotFoundError as error:
        raise ValueError("Notion CLI (`ntn`) is unavailable.") from error
    except (ValueError, KeyError, TypeError) as error:
        raise ValueError("Unexpected Company Phonebook response. Check the Notion source.") from error

    if not people:
        raise ValueError("The Company Phonebook returned no named rows.")
    people.sort(key=lambda person: person[0].casefold())
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as cache:
        temporary = Path(cache.name)
        try:
            json.dump(people, cache, ensure_ascii=False)
            cache.close()
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)
    return people


def read_cache(path, fields):
    try:
        people = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as error:
        raise ValueError("Invalid cache. Run `sure-people --refresh`.") from error
    if not isinstance(people, list) or not people or any(
        not isinstance(row, list) or len(row) != len(fields) + 1
        or not isinstance(row[0], str) or not row[0]
        or any(value is not None and not valid_identity(field, value)
               for field, value in zip(fields, row[1:]))
        for row in people
    ):
        raise ValueError("Invalid cache. Run `sure-people --refresh`.")
    return people


def load_cache(path, field):
    try:
        return read_cache(path, IDENTITY_PATTERNS)
    except FileNotFoundError:
        if field == "github":
            try:
                return read_cache(path.with_name("github.json"), ("github",))
            except FileNotFoundError:
                pass
        return refresh(path)


def resolve(people, name, field):
    key = " ".join(name.casefold().split())
    if " " in key:
        matches = [row for row in people if row[0].casefold() == key]
    else:
        key = key.strip(NAME_PUNCTUATION)
        matches = [
            row for row in people
            if key and key in (word.strip(NAME_PUNCTUATION) for word in row[0].casefold().split())
        ]
    if not matches:
        raise ValueError(f"No teammate matches {name!r}. Check the name or run `sure-people --refresh`.")
    if len(matches) > 1:
        names = ", ".join(repr(row[0]) for row in matches)
        raise ValueError(f"Ambiguous name {name!r}: {names}. Ask which teammate they mean.")
    full_name, *identities = matches[0]
    value = dict(zip(IDENTITY_PATTERNS, identities))[field]
    if value is None:
        label = {"github": "GitHub login", "slack_id": "Slack member ID", "slack_handle": "Slack handle"}[field]
        raise ValueError(f"No usable {label} in the Company Phonebook for {full_name!r}.")
    return f"<@{value}>" if field == "slack_id" else value


def main():
    parser = argparse.ArgumentParser(prog="sure-people", description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--slack", dest="field", action="store_const", const="slack_id",
                      help="print a Slack user mention")
    mode.add_argument("--slack-handle", dest="field", action="store_const", const="slack_handle",
                      help="print the Phonebook's Slack @handle")
    mode.add_argument("--refresh", action="store_true", help="replace the cache from Notion")
    parser.set_defaults(field="github")
    parser.add_argument("name", nargs="?", help="first or full name (prints a GitHub login by default)")
    args = parser.parse_args()
    if args.refresh and args.name is not None:
        parser.error("--refresh takes no name")
    if not args.refresh and (args.name is None or not args.name.strip()):
        parser.error("a name is required for lookup")
    cache_home = Path(os.environ.get("XDG_CACHE_HOME", ""))
    if not cache_home.is_absolute():
        cache_home = Path.home() / ".cache"
    path = cache_home / "sure-people" / "people.json"
    try:
        if args.refresh:
            people = refresh(path)
            github_count = sum(login is not None for _, login, _, _ in people)
            slack_count = sum(member_id is not None for _, _, member_id, _ in people)
            print(f"Cached {len(people)} teammates ({github_count} with GitHub logins, "
                  f"{slack_count} with Slack member IDs).")
        else:
            print(resolve(load_cache(path, args.field), args.name, args.field))
    except (OSError, ValueError) as error:
        print(f"sure-people: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
