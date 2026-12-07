# Model routing

AStack skills are orchestrators: they talk to the user, decide, and read GitHub. They hand
every piece of real work to one of five agents, and each agent pins its own model and effort.
The routing lives in the agents, not the skills, because in Claude Code a skill's `model` only
applies when the user types `/name`; an agent's `model` and `effort` apply every time it runs.

| Agent | Work | Claude Code | Codex |
|---|---|---|---|
| **builder** | Difficult code: features, multi-file changes, architecture, migrations, security, root-cause debugging, reviews | `astack:builder`: `claude-opus-5-5`, effort `high` | `astack_builder`: `gpt-6.2-sol`, `high` |
| **tweaker** | Small contained edits: copy, style, small UI, renames, config bumps | `astack:tweaker`: `claude-opus-5-5`, effort `medium` | `astack_tweaker`: `gpt-6.2-sol`, `high` |
| **scout** | Read-only fact finding: code search, `gh` reads, docs, versions | `astack:scout`: `claude-haiku-5-5`, effort `high` | `astack_scout`: `gpt-6.2-sol`, `low` |
| **clerk** | Mechanical, fully specified `gh` writes in bulk | `astack:clerk`: `claude-haiku-5-5`, effort `high` | `astack_clerk`: `gpt-6.2-sol`, `low` |
| **writer** | PR descriptions: summary, file table, diagram, criteria with evidence, risk | `astack:writer`: `claude-haiku-5-5`, effort `high` | `astack_writer`: `gpt-6.2-sol`, `medium` |

To change a tier, edit one line in `agents/<name>.md` (Claude Code) or
`codex/agents/astack_<name>.toml` (Codex), and keep the pair's instructions in sync.

## How to delegate

- **Claude Code**: call the Agent tool with `subagent_type` set to the agent's name above.
- **Codex**: spawn the custom agent by its name above.

A brief is self-contained: the agent sees none of the conversation. Open it with the goal in
one sentence (what the work gives its user), then the issue number and body, its acceptance
criteria, the branch, the facts already found, and what to return.
For the builder and tweaker, include the full text of `docs/slop.md`, the project's check
commands in order, and the absolute path of `scripts/checks.sh`, which saves the checks report
for the commit and exactly those commands (the **build** skill's verify step). For the clerk,
include the exact `gh` commands from `docs/github.md` it should use.

**Fix rounds**: review findings, failed checks, red CI, and conflicts that touch logic go back
to the agent that wrote the code. In Claude Code, continue it with SendMessage, using the agent
id its report came back with, and send the findings, the failing output, and the goal. It
keeps what it already read and why it wrote the code, so it doesn't re-read the repo. Brief a
fresh agent of the same tier, with the earlier report, only when that agent can't be reached,
such as in a new session. In Codex, brief a fresh agent that way every round.

## Choosing the agent

- An issue labelled `tier:hard` goes to the **builder**; `tier:small` goes to the **tweaker**.
  Unlabelled: builder when in doubt. A tweaker that reports "bigger than it looked" hands off
  to the builder with its findings.
- Anything that needs facts you do not have: **scout**. Run independent scouts in parallel.
  The repo's AStack state (setup variables, open issues, PRs, CI, releases) comes from
  `scripts/status.sh` instead: one read-only command, no agent.
- Writing or updating a PR description: **writer**, through the **pr** skill. The builder's
  report supplies the diagram sketch, so the writer assembles rather than re-derives.
- Three or more GitHub writes whose content is already decided: **clerk**. One or two: do them
  yourself; a delegation costs more than the call.
- Talking with the user, making decisions, and writing specs stay in the orchestrating session.

## Caveats

- `effort` overrides the session's effort level but not the `CLAUDE_CODE_EFFORT_LEVEL`
  environment variable; `xhigh` and `max` are Opus-only.
- Setting `CLAUDE_CODE_SUBAGENT_MODEL` with `CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` overrides
  every agent's `model`, which defeats this routing.
- Every Claude Code agent lists its `tools`. An agent without the list inherits every MCP tool
  in the session, and their names and instructions load on each of its calls.
- Every call re-reads the session's whole context, so each call in a long session costs more.
  AStack keeps its state on GitHub: `/clear` between issues loses nothing, and an astack mode
  run picks up from its run issue after compaction. In Claude Code,
  `CLAUDE_CODE_AUTO_COMPACT_WINDOW` sets the auto-compact window to a token count of 100000 or
  more, so a long run on a model with a large context window compacts sooner.
- Codex plugins do not ship custom agents, so the Codex agents are installed by copying
  `codex/agents/*.toml` to `~/.codex/agents/` (see the README).
