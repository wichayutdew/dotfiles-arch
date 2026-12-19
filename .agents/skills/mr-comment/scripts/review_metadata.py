import argparse
import json
from pathlib import Path
import re
import sys


MARKER_START = "<!-- ai-only-start -->"
MARKER_END = "<!-- ai-only-end -->"
JIRA_KEY = r"[A-Z][A-Z0-9_]*-[0-9]+"
SHA = re.compile(r"(?:[a-f0-9]{40}|[a-f0-9]{64})")


def load(path):
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError("metadata input must be an object")
    return data


def scope_of(data):
    scope = data.get("scope", data)
    if not isinstance(scope, dict):
        raise ValueError("final scope required")
    for key in ("capability", "behavior", "proof"):
        value = scope.get(key)
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f"scope {key} required")
    acceptance = scope.get("acceptance")
    if not isinstance(acceptance, list) or not acceptance or any(not isinstance(item, str) or not item.strip() for item in acceptance):
        raise ValueError("current acceptance criteria required")
    for key in ("superseded", "evidenceLinks"):
        values = scope.get(key) or []
        if not isinstance(values, list) or any(not isinstance(item, str) for item in values):
            raise ValueError(f"scope {key} must be strings")
    return scope


def validate_title(title, jira_ticket):
    if jira_ticket is not None and (
        not isinstance(jira_ticket, str) or not re.fullmatch(JIRA_KEY, jira_ticket)
    ):
        raise ValueError("jiraTicket must be a Jira issue key")
    prefix = f"[{jira_ticket}] " if jira_ticket else ""
    subject = title.removeprefix("Draft: ")
    if not subject.startswith(prefix):
        raise ValueError("title must start with the Jira issue key in brackets")
    summary = subject[len(prefix):]
    if (
        not summary
        or summary != summary.strip()
        or summary.startswith("[")
        or len(summary.splitlines()) != 1
        or len(summary.split()) > 8
    ):
        raise ValueError("title needs a concise implementation summary of at most eight words")


def validate_fallback(description, jira_ticket=None):
    if not isinstance(description, str) or not description.strip():
        raise ValueError("fallback description required")
    headings = ["# Jira ticket"]
    if "# Experiment Id" in description.splitlines():
        headings.append("# Experiment Id")
    headings.extend(["# Problem(s) / Goal(s)", "# Benefit(s)", "# Change(s)", "# Acceptance criteria(s)"])
    actual = [line for line in description.splitlines() if line in headings]
    if actual != headings:
        raise ValueError("fallback description must include the required headings in order")
    sections = re.split(r"(?m)^# [^\n]+\n", description)[1:]
    if len(sections) != len(headings) or any(not section.strip() for section in sections):
        raise ValueError("fallback description sections need content")
    if jira_ticket:
        jira_section = description.partition("# Jira ticket\n")[2].split("\n# ", 1)[0]
        if not re.search(rf"https?://[^\s)]+/{re.escape(jira_ticket)}\b", jira_section):
            raise ValueError("Jira ticket section needs the linked Jira issue URL")
    acceptance = description.partition("# Acceptance criteria(s)\n")[2]
    if "| Acceptance criteria | Proof |" not in acceptance.splitlines():
        raise ValueError("acceptance criteria section needs the acceptance criteria and proof table")


def title_for(capability):
    text = capability.strip()
    if text.casefold().startswith("add "):
        text = text[4:].strip()
    if not text:
        raise ValueError("final capability required")
    return "feat: add " + text


def canonical_summary(scope):
    behavior = scope["behavior"].strip()
    lines = ["## Behavior", behavior, "", "## Acceptance"]
    for item in scope["acceptance"]:
        lines.append("- " + item.strip())
    lines.extend(["", "## Validation", f"- current: passed — {behavior} {scope['proof'].strip()}"])
    text = "\n".join(lines).strip() + "\n"
    reject_superseded(text, scope, "final summary")
    if text.startswith("Update:") or text.startswith("Progress:") or "\nUpdate:" in text or "\nProgress:" in text:
        raise ValueError("chronology leaked into summary")
    return text


def reject_superseded(text, scope, where):
    folded = text.casefold()
    for phrase in scope.get("superseded") or []:
        if phrase.strip() and phrase.casefold() in folded:
            raise ValueError(f"superseded contract remains in the {where}")


def split_region(text):
    start_count, end_count = text.count(MARKER_START), text.count(MARKER_END)
    if start_count != end_count or start_count > 1:
        raise ValueError("malformed metadata markers")
    if not start_count:
        return None
    start, end = text.index(MARKER_START), text.index(MARKER_END)
    if start > end:
        raise ValueError("malformed metadata markers")
    return text[:start], text[start + len(MARKER_START):end], text[end + len(MARKER_END):]


def refresh(data):
    scope = scope_of(data)
    prior = data.get("priorDescription", "")
    if not isinstance(prior, str):
        raise ValueError("priorDescription must be a string")
    title = data.get("priorTitle", title_for(scope["capability"]))
    if not isinstance(title, str) or not title.strip():
        raise ValueError("priorTitle must be a nonempty string")
    summary = data.get("fallbackDescription")
    if summary is None:
        summary = canonical_summary(scope)
    else:
        validate_fallback(summary, data.get("jiraTicket"))
        if split_region(summary) is not None:
            raise ValueError("fallback description must exclude managed markers")
        summary = summary.strip() + "\n"
    region = split_region(prior)
    before, after = (region[0], region[2]) if region else (prior, "")
    missing = [link.strip() for link in scope.get("evidenceLinks") or []
               if link.strip() and link.strip() not in before + summary + after]
    if missing:
        summary += "\n## Evidence\n" + "\n".join(missing) + "\n"
    owned = MARKER_START + "\n" + summary + MARKER_END
    if region:
        description = before + owned + after
    else:
        separator = "" if not before or before.endswith("\n\n") else ("\n" if before.endswith("\n") else "\n\n")
        description = before + separator + owned + "\n"
    return {"title": title, "description": description}


def check(data, expected):
    if not isinstance(expected, str) or not SHA.fullmatch(expected):
        raise ValueError("expected revision must be a full SHA")
    if data.get("revision") != expected:
        raise ValueError("recorded source SHA is stale")
    assessment = data.get("assessment")
    if not isinstance(assessment, dict) or assessment.get("title") is not True or assessment.get("description") is not True:
        raise ValueError("title and description must both be assessed")
    for field in ("title", "description"):
        if not isinstance(data.get(field), str) or not data[field].strip():
            raise ValueError(f"desired {field} required")
    readback = data.get("readback")
    if not isinstance(readback, dict):
        raise ValueError("readback required")
    if readback.get("revision") != expected:
        raise ValueError("readback source SHA is stale")
    if readback.get("title") != data["title"] or readback.get("description") != data["description"]:
        raise ValueError("desired field differs from host readback")
    scope = scope_of(data)
    if "priorTitle" in data and data["title"] != data["priorTitle"]:
        raise ValueError("existing title changed")
    region = split_region(data["description"])
    if region is None:
        raise ValueError("managed metadata region required")
    before, summary, after = region
    fallback = data.get("repositoryTemplate") is False or "fallbackDescription" in data
    if fallback:
        validate_fallback(summary, data.get("jiraTicket"))
    if "priorDescription" in data:
        prior = data["priorDescription"]
        if not isinstance(prior, str):
            raise ValueError("priorDescription must be a string")
        previous = split_region(prior)
        if previous:
            preserved = (before, after) == (previous[0], previous[2])
        else:
            preserved = before.startswith(prior) and not before[len(prior):].strip() and not after.strip()
        if not preserved:
            raise ValueError("description outside the managed region changed")
    if scope["behavior"] not in summary or scope["proof"] not in summary:
        raise ValueError("description does not explain the final behavior and current proof")
    for item in scope["acceptance"]:
        rendered = item.strip().replace("|", "\\|").replace("\n", "<br>") if fallback else item
        if rendered not in summary:
            raise ValueError("description omits a current acceptance criterion")
    reject_superseded(summary, scope, "managed description")
    for snippet in data.get("preserved") or []:
        if not isinstance(snippet, str) or snippet not in data["description"]:
            raise ValueError("unrelated section missing")
    for link in scope.get("evidenceLinks") or []:
        if link.strip() and link not in data["description"]:
            raise ValueError("evidence link missing")
    return {"revision": expected, "title": data["title"], "idempotent": True}


def main():
    parser = argparse.ArgumentParser(description="Refresh and verify managed review metadata at the final implementation revision.")
    parser.add_argument("command", choices=["refresh", "check"])
    parser.add_argument("--input", required=True, type=Path)
    parser.add_argument("--expected-revision")
    args = parser.parse_args()
    data = load(args.input)
    if args.command == "refresh":
        print(json.dumps(refresh(data), indent=2))
        return
    if not args.expected_revision:
        parser.error("check requires --expected-revision")
    print(json.dumps(check(data, args.expected_revision), indent=2))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, KeyError, TypeError, json.JSONDecodeError) as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(3)
