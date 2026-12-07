import json
import os
import re
import subprocess

# Match the existing ubiquity/action-conventional-commits rules.
TYPES = {
    "feat", "fix", "docs", "style", "refactor", "test", "build", "perf", "ci",
    "chore", "revert", "merge", "update", "wip",
}
EXCEPTIONS = ("Merge ", "Revert ", "Update ", "Initial commit")


def is_conventional(message):
    if message.startswith(EXCEPTIONS):
        return True
    prefix = message.split(":", 1)[0].lower()
    prefix = re.sub(r"\(\S*?\)", "", prefix, count=1)
    return re.sub(r"[^a-z]", "", prefix) in TYPES


with open(os.environ["GITHUB_EVENT_PATH"], encoding="utf-8") as event_file:
    event = json.load(event_file)

if os.environ["GITHUB_EVENT_NAME"] == "pull_request":
    head = event["pull_request"]["head"]["sha"]
    message = subprocess.check_output(["git", "show", "-s", "--format=%B", head], text=True)
else:
    commits = event["commits"]
    if not commits:
        print("No commits to check.")
        raise SystemExit(0)
    message = commits[-1]["message"]

if not is_conventional(message):
    raise SystemExit("The latest commit message does not follow Conventional Commits.")
print("The latest commit message follows Conventional Commits.")
