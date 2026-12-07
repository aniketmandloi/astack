#!/usr/bin/env bash
# Prints the current repo's AStack state from GitHub as one compact report. Read-only.
# Exits 1 when any read failed; those sections say ERROR and are unknown, not empty.
set -uo pipefail

failed=0
# block <what> <command...>: prints the command's lines, "none" when it prints nothing.
block() {
  local what=$1 out
  shift
  if out=$("$@"); then
    if [ -n "$out" ]; then printf '%s\n' "$out"; else echo "  none"; fi
  else
    echo "  ERROR: could not read $what (unknown, not empty)"
    failed=1
  fi
}
# line <prefix> <what> <command...>: prints the prefix and the command's one-line output.
line() {
  local prefix=$1 what=$2 out
  shift 2
  if out=$("$@"); then
    echo "$prefix$out"
  else
    echo "${prefix}ERROR: could not read $what (unknown)"
    failed=1
  fi
}

repo=$(gh repo view --json nameWithOwner,visibility,defaultBranchRef \
  --jq '"\(.nameWithOwner) \(.visibility | ascii_downcase) \(.defaultBranchRef.name)"') || {
  echo "No GitHub repo here: gh repo view failed."
  exit 1
}
read -r name visibility default <<<"$repo"
echo "repo: $name ($visibility), default branch $default"

echo "variables (an ASTACK_ variable not listed is unset):"
block "repo variables" gh variable list --json name,value \
  --jq '.[] | select(.name | startswith("ASTACK_")) | "  \(.name)=\(.value)"'
line "astack labels: " "labels" gh label list --limit 200 --json name \
  --jq '[.[] | select(.name | startswith("astack:"))] | length'
line "astack-setup PR: " "the astack-setup PR" gh pr list --head astack-setup --state all --limit 1 \
  --json number,state,url --jq 'if length > 0 then .[0] | "#\(.number) \(.state) \(.url)" else "none" end'
echo "tracked files outside docs, dotfiles, and markdown: $(git ls-files | grep -cvE '^(docs/|\.)|\.md$')"

echo
echo "open astack issues (number, labels, assignees, open blockers, title):"
block "open issues" gh api --paginate 'repos/{owner}/{repo}/issues?state=open&per_page=100' --jq '
  .[] | select(.pull_request | not) | select(any(.labels[].name; startswith("astack:")))
  | "  #\(.number) [\([.labels[].name | select(test("^(astack|status|tier|decision):"))] | join(" "))]"
    + " assignees:\(if (.assignees | length) > 0 then [.assignees[].login] | join(",") else "none" end)"
    + " blocked-by:\(.issue_dependencies_summary.blocked_by // 0) \(.title)"'

echo
echo "open run, Waiting on you:"
block "the run issue" gh issue list --label astack:run --state open --limit 1 --json number,title,body --jq '
  if length > 0 then .[0] | "  #\(.number) \(.title)\n"
    + ((.body | capture("(?s)## Waiting on you\\s*\n(?<w>.*?)(\n## |$)").w | sub("\\s+$"; ""))
      // "  (no Waiting on you section)")
  else empty end'

echo
echo "open PRs (number, branch, head, mergeable, checks, last review, title):"
block "open PRs" gh pr list --state open --json number,title,headRefName,headRefOid,mergeable,isDraft,statusCheckRollup,reviews --jq '
  def checks: [.statusCheckRollup[]?
      | (if .__typename == "StatusContext" then .state
         elif .status == "COMPLETED" then .conclusion
         else "PENDING" end) as $v
      | if ($v | IN("SUCCESS", "NEUTRAL", "SKIPPED")) then "pass"
        elif ($v | IN("FAILURE", "ERROR", "TIMED_OUT", "CANCELLED", "ACTION_REQUIRED", "STARTUP_FAILURE")) then "fail"
        elif ($v | IN("PENDING", "EXPECTED")) then "pending"
        else (($v // "unknown") | ascii_downcase) end]
    | group_by(.) | map("\(length) \(.[0])") | join(", ")
    | if . == "" then "none" else . end;
  def review($head): [.reviews[] | select(.body | startswith("Reviewed at"))] | last
    | if . == null then "none" else
        (.body | split("\n") | map(select(length > 0)) | .[0:2] | join(" / ")) as $text
        | ((.body | capture("Reviewed at `?(?<sha>[0-9a-f]{7,40})").sha) // "") as $sha
        | "\($text) (\(if $sha != "" and ($head | startswith($sha)) then "at head" else "not at head" end))"
      end;
  .[] | "  #\(.number)\(if .isDraft then " draft" else "" end) \(.headRefName) head \(.headRefOid[0:7])"
    + " mergeable:\(.mergeable) checks:\(checks) review:\(review(.headRefOid)) \(.title)"'

echo
echo "latest run per workflow on $default:"
block "workflow runs" gh run list --branch "$default" --limit 30 \
  --json workflowName,status,conclusion,headSha,createdAt,url --jq '
  group_by(.workflowName) | map(max_by(.createdAt)) | .[]
  | "  \(.workflowName): \(if .status == "completed" then .conclusion else .status end)"
    + " at \(.headSha[0:7]) \(.createdAt) \(.url)"'

line "last release: " "releases" gh release list --limit 1 --json tagName,publishedAt \
  --jq 'if length > 0 then .[0] | "\(.tagName) \(.publishedAt)" else "none" end'

if [ "$failed" = 1 ]; then
  echo
  echo "Some reads failed. Sections marked ERROR are unknown, not empty."
fi
exit "$failed"
