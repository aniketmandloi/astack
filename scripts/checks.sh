#!/usr/bin/env bash
# Runs a project's check commands and saves the report for the commit, so a later step on the
# same commit reads the report instead of running the checks again.
#
#   checks.sh run "<command>" ["<command>" ...]   run each command from the repo root
#   checks.sh show                                print the report saved for HEAD
#
# A report is saved only when HEAD stayed the same and the working tree was clean before every
# command and after the last, so it always describes one commit.
# `run` exits 1 when a command fails; `show` exits 1 when HEAD has no report.
set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 2
head=$(git rev-parse HEAD) || exit 2
dir=$(git rev-parse --git-path astack)
report="$dir/checks-$head.txt"
clean() { local status; status=$(git status --porcelain) && [ -z "$status" ]; }
unchanged() { [ "$(git rev-parse HEAD)" = "$head" ] && clean; }

case "${1:-}" in
  show)
    if clean && [ -f "$report" ]; then
      cat "$report"
    else
      echo "No checks report for $head with a clean tree."
      exit 1
    fi
    ;;
  run)
    shift
    [ $# -gt 0 ] || { echo 'usage: checks.sh run "<command>" ...' >&2; exit 2; }
    out=$(mktemp)
    result=$(mktemp)
    failed=0
    saveable=yes
    echo "Checks at $head:" >"$result"
    for cmd in "$@"; do
      unchanged || saveable=no
      start=$SECONDS
      if bash -c "$cmd" >"$out" 2>&1; then
        echo "pass  $cmd ($((SECONDS - start))s)" >>"$result"
      else
        code=$?
        failed=1
        echo "FAIL  $cmd (exit $code, $((SECONDS - start))s), last 40 lines:" >>"$result"
        tail -n 40 "$out" | sed 's/^/      /' >>"$result"
      fi
    done
    cat "$result"
    unchanged || saveable=no
    if [ "$saveable" = yes ]; then
      mkdir -p "$dir"
      mv "$result" "$report"
    else
      echo "Not saved: HEAD moved, or the tree was not verifiably clean, while the checks ran."
      rm -f "$result"
    fi
    rm -f "$out"
    exit "$failed"
    ;;
  *)
    echo 'usage: checks.sh run "<command>" ... | checks.sh show' >&2
    exit 2
    ;;
esac
