#!/usr/bin/env bash
# Runs a project's check commands and saves the report for the commit, so a later step on the
# same commit reads the report instead of running the checks again.
#
#   checks.sh run "<command>" ["<command>" ...]    run each command from the repo root
#   checks.sh show "<command>" ["<command>" ...]   print the report saved for HEAD and exactly
#                                                  these commands, in this order
#
# A report is keyed by HEAD and the exact command list, so replaying it stands for rerunning
# those commands on that commit; what a command does to the tree inside itself is part of the
# command. It's saved only when HEAD stayed the same and the working tree was verifiably clean
# before every command and after the last.
# `run` exits 1 when a command fails; `show` exits 1 when there is no such report.
set -uo pipefail

usage() { echo 'usage: checks.sh run|show "<command>" ...' >&2; exit 2; }
mode=${1:-}
[ "$mode" = run ] || [ "$mode" = show ] || usage
shift
[ $# -gt 0 ] || usage

cd "$(git rev-parse --show-toplevel)" || exit 2
head=$(git rev-parse HEAD) || exit 2
dir=$(git rev-parse --git-path astack)
key=$(printf '%s\0' "$@" | git hash-object --stdin) || exit 2
report="$dir/checks-$head-$key.txt"
clean() { local status; status=$(git status --porcelain) && [ -z "$status" ]; }
unchanged() { [ "$(git rev-parse HEAD)" = "$head" ] && clean; }

if [ "$mode" = show ]; then
  if clean && [ -f "$report" ] && saved=$(cat "$report") && [ -n "$saved" ]; then
    printf '%s\n' "$saved"
    exit 0
  fi
  echo "No checks report for $head with these commands and a clean tree."
  exit 1
fi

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
