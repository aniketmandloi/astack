---
name: build
description: Build one GitHub issue end to end - claim it, branch, have the right-tier agent implement it test-first, verify, review on the branch (slop included) until clean, then open one PR that closes it and babysit it. Use for any feature, slice, UI change, small tweak, or behaviour-preserving refactor. Takes an issue number, a plain description of a small change (it files the issue first), or nothing (it picks the next ready issue).
argument-hint: "[issue | description]"
---

# Build

Turn one issue into one PR. Conventions: `../../docs/github.md`. Routing: `../../docs/routing.md`.

## 1. Pick the issue

- **Issue given**: read it with its comments.
- **Description given**: it must fit one session with no open decisions; otherwise route it
  through the **grill** and **spec** skills first. File it as an `astack:slice` issue with
  acceptance criteria you draft and the user confirms, labelled `status:ready` and a tier.
- **Nothing given**: take the oldest startable `status:ready` issue (no open blocker, no
  assignee) and tell the user which one.

Stop if it has open blockers or someone else's assignee. If it has no testable acceptance
criteria, draft them and get the user's confirmation, then add them to the issue.

## 2. Claim and branch

Claim it (assignee plus `status:in-progress`). Branch `<n>-<slug>` from an up-to-date `main`.
Never build on `main`.

## 3. Implement through the right agent

Send `tier:hard` to the **builder** agent and `tier:small` to the **tweaker** agent; when
unlabelled, judge by the rules in `../../docs/routing.md` and add the label.

**Refactor mode**: when the issue changes structure without changing behaviour (rename,
extract, move, dedupe, simplify, replace an internal API), say so in the brief and send it to
the builder whatever the tier. Its acceptance criteria are "behaviour unchanged, shown by
tests" plus the structural target. In verify, the existing tests must pass without edits.
Any test change needs a reason in the PR, and any behaviour change is split out into its
own issue. Use a **scout**
first if the brief needs facts about the code that you don't have.

The brief opens with the goal in one sentence, then holds: the repo path and branch, the issue
title, body, and acceptance criteria, relevant comments, facts already found, the full text of
`../../docs/slop.md`, the project's check commands in order and the absolute path of
`../../scripts/checks.sh` (both under Verify), whether hands-on checks are `agent` (run
end-to-end tests locally) or not (CI runs them; `../../docs/app-checks.md`), and the
instruction to work test-first, commit each verified step, and return its report. If the
tweaker reports the change is bigger than it looked, re-brief the builder with its findings and
relabel `tier:hard`.

## 4. Verify

Don't trust the report alone, and don't repeat its work either. The project's check commands
are the Commands in the AStack block of `AGENTS.md` (test, lint and format, typecheck, build),
or the repo's own when it has no block, plus the CI gate's commands when the repo has them
(`../../docs/slop.md`). Run `bash ../../scripts/checks.sh show "<command>" ...` with those
commands in that order, resolving the path from this skill's directory. It prints the report
saved for exactly those commands on the current commit, which stands for running them again. If
there's none, run `bash ../../scripts/checks.sh run` with the same commands yourself. Either
way, only one line per check and the end of each failure enter this session. Send failures back
to the agent that wrote the code (`../../docs/routing.md`, "Fix rounds") with the output.

Then read `git diff --stat main...HEAD`, and check the change for environment leaks:
hard-coded URLs or keys, a new variable missing from `.env.example`, a migration that isn't
safe against production. If the change adds, removes, or changes a project command, or sets a
new convention, the AStack block in `AGENTS.md` must be updated in the same branch
(`../../docs/agents-md.md`). If it changes behaviour that the README or other user-facing docs
describe, they are updated in the same branch too. Review checks each acceptance criterion
against the code, so verify doesn't.

## 5. Review, before any PR

Run the **review** skill in branch mode, automatically. It's also the change's slop pass: a
fresh agent that didn't write the code checks the diff against every rule in
`../../docs/slop.md`, whatever the tier. It first asks whether to review here or in another
CLI, once per issue. Nothing is pushed and no PR exists yet, so fix rounds cost no CI minutes.
On changes needed, send the findings to the agent that wrote the code (`../../docs/routing.md`,
"Fix rounds"), verify the fixes, and run review again; the second pass is a delta review of
just the new commits. Repeat until the verdict is ready. After two rounds that aren't ready,
show the user what remains and stop. Record the number of rounds with slop findings and each
finding's slop rule for the PR's Deslop section; `retro` learns from it.

## 6. Open the PR

Run the **pr** skill with the issue, the builder's report and diagram sketch, the review
result, the checks, and the Deslop record from review. It pushes the branch, opens the PR on
the reviewed commit, and posts the review as the first comment. CI runs once, on code that's
already been reviewed.

## 7. Hands-on checks

For a user-facing change, follow `../../docs/app-checks.md`. Read `ASTACK_APP_CHECKS`, and ask
the user if it's unset. With `agent`, run the checks and post the results. With `manual`, post
the "Checks for you" comment on the issue and link it from the PR. Never start a dev server
unless the user chose `agent`.

## 8. Babysit

Run the **babysit** skill. It handles anything that only shows up once the PR is open (a red CI
run, a conflict, a comment) and keeps the PR merge-ready. Merging stays the user's call.

Outside astack mode, end with one line: the work is on GitHub, so `/clear` (a new session in
Codex) before the next issue loses nothing, and `/astack:help` (Codex: `$help`) picks up from
there.
