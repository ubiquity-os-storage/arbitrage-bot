#!/usr/bin/env bash
set -euo pipefail

build=false
cypress=false
jest=false
knip=false
spellcheck=false

run_all() {
  build=true
  cypress=true
  jest=true
  knip=true
  spellcheck=true
}

changed_files=$(mktemp)
trap 'rm -f "$changed_files"' EXIT

if [[ $GITHUB_EVENT_NAME == pull_request ]] &&
    base=$(git merge-base "$PR_BASE" "$PR_HEAD"); then
  head=$PR_HEAD
elif [[ $GITHUB_EVENT_NAME == push && $GITHUB_REF_TYPE == branch ]]; then
  base=$PUSH_BEFORE
  head=$GITHUB_SHA
else
  base=
fi

if [[ -z $base || $base =~ ^0+$ ]] || ! git diff --no-renames --name-only -z "$base" "$head" -- > "$changed_files"; then
  # Manual runs, tags, new branches, and unavailable history get full checks.
  run_all
else
  while IFS= read -r -d '' path; do
    case "$path" in
      README.md|.github/pull_request_template.md|ci-optimization-report.md)
        # The existing cspell command's shell glob omits root files and hidden directories.
        ;;
      docs/*.md|.cspell.json)
        spellcheck=true
        ;;
      tests/*|jest.config.json)
        jest=true
        knip=true
        case "$path" in
          *.json|*.css|*.log) ;;
          *) spellcheck=true ;;
        esac
        ;;
      cypress/*|cypress.config.ts)
        cypress=true
        knip=true
        case "$path" in
          *.json|*.css|*.log) ;;
          *) spellcheck=true ;;
        esac
        ;;
      .github/knip.ts|.eslintrc)
        knip=true
        spellcheck=true
        ;;
      static/*.css)
        build=true
        cypress=true
        jest=true
        knip=true
        ;;
      *)
        # Shared inputs and unfamiliar paths can affect any check.
        run_all
        break
        ;;
    esac
  done < "$changed_files"
fi

{
  printf 'build=%s\n' "$build"
  printf 'cypress=%s\n' "$cypress"
  printf 'jest=%s\n' "$jest"
  printf 'knip=%s\n' "$knip"
  printf 'spellcheck=%s\n' "$spellcheck"
} >> "$GITHUB_OUTPUT"
