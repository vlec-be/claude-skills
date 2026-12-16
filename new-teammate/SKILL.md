---
name: new-teammate
description: Spawn a teammate Claude agent (project analyzer, tester, reviewer, developer or documenter) in a tmux/psmux pane next to this Claude, which drives it as lead. Falls back to an in-session subagent when no multiplexer is found. Use when the user says "new teammate", "spawn an agent", "add a reviewer/tester/developer/analyzer/documenter".
---

# new-teammate

Start a teammate agent that runs in its own pane of the `agents` multiplexer session (tmux on Linux/macOS, psmux on Windows) and is controlled by **you, the lead Claude** that started it. If no multiplexer is available, run the teammate inside the current session as a subagent instead.

Work through the steps in order. Use the Bash tool for shell commands (on Windows that is Git Bash, so the bash snippets below work on every OS).

## 1. Ask what to spawn

If the user's message already gives the role and task, skip this step. Otherwise ask with **AskUserQuestion** (both questions in one call):

1. **Role** — "What kind of teammate should I start? (For a Documenter, choose Other and type documenter.)"
   - Project analyzer — maps the codebase, stack, build/test commands, architecture and risks (read-only)
   - Tester — writes and runs tests, reports failures with repro steps
   - Reviewer — reviews changes for bugs, security and conventions (read-only)
   - Developer — implements changes and verifies them
   (AskUserQuestion allows only 4 options, so the fifth role, **Documenter** — writes and updates documentation, is reached through Other. Map any typed answer containing "doc" to `documenter`.)
2. **Task** — "What should it work on? (Pick Other to type a task)"
   - Role default — use the default task for the role (see the table in step 4)
   - No task yet — start it idle and wait for my instructions

A typed answer ("Other") to the Task question is the task.

## 2. Detect the multiplexer

```bash
case "$(uname -s 2>/dev/null)" in
  MINGW*|MSYS*|CYGWIN*) PLAT=windows ;;
  Darwin)               PLAT=macos ;;
  *)                    PLAT=linux ;;
esac
[ "${OS:-}" = "Windows_NT" ] && PLAT=windows   # Windows sets OS=Windows_NT
OS=$PLAT
if [ "$OS" = windows ]; then
  MUX=$(command -v psmux || command -v tmux || true)
else
  MUX=$(command -v tmux || true)
fi
echo "OS=$OS MUX=${MUX:-none} TMUX_PANE=${TMUX_PANE:-none}"
```

- `MUX` empty → go to **step 7 (fallback)**.
- Otherwise remember `OS`, `MUX` and the lead's own pane id `TMUX_PANE` (may be `none` if this Claude is not running inside the multiplexer — that is fine).

## 3. Decide where the pane goes

**Preferred: right next to the lead.** If this Claude runs inside the multiplexer, the teammate pane is split off the lead's own pane, in the same window, so the user sees both side by side.

```bash
LEAD="${TMUX_PANE:-}"
# some builds don't export TMUX_PANE; ask the server for the pane we're in
[ -z "$LEAD" ] && [ -n "${TMUX:-}" ] && LEAD=$("$MUX" display-message -p '#{pane_id}' 2>/dev/null)
if [ -n "$LEAD" ]; then
  TARGET="$LEAD"            # split next to the lead
else
  "$MUX" has-session -t agents 2>/dev/null || "$MUX" new-session -d -s agents -c "$PWD"
  TARGET="agents"           # lead is outside the multiplexer: use the agents session
fi
echo "LEAD=${LEAD:-none} TARGET=$TARGET"
```

If you had to create the `agents` session, tell the user they can watch it with `psmux attach -t agents` (Windows) or `tmux attach -t agents`.

## 4. Write the teammate brief

Pick an id: `<role>-<HHMMSS>`, e.g. `reviewer-153012` (roles: `analyzer`, `tester`, `reviewer`, `developer`, `documenter`).

```bash
ID="reviewer-$(date +%H%M%S)"     # adjust role
mkdir -p ".agents/$ID"
# keep teammate files out of git without touching .gitignore
[ -d .git ] && { grep -qx '.agents/' .git/info/exclude 2>/dev/null || echo '.agents/' >> .git/info/exclude; }
```

Then use the **Write** tool to create `.agents/<ID>/brief.md` with this content, filling the placeholders:

```markdown
# Teammate brief — <ID>

You are **<ID>**, a <ROLE TITLE> teammate. A lead Claude session controls you.
Messages typed into your session that start with `[lead]` come from the lead; follow them.
The human may also type to you directly; they outrank the lead.

## Role
<ROLE INSTRUCTIONS from the table below>

## Task
<TASK — or the role default — or: "None yet. Set status to waiting and wait for a [lead] message.">

## Protocol (always)
- Keep `.agents/<ID>/status.md` as ONE line: `STATE: <working|waiting|blocked|done> — <short summary>`. Update it when you start, when blocked, and when finished.
- Put your full results in `.agents/<ID>/report.md` (overwrite per task; newest task first is fine).
- When a task is done: write the report, set `STATE: done`, then stop and wait. Do not start unrelated work.
- If you need a decision, set `STATE: blocked — <question>` and wait.
- Never type into other panes, never kill panes, never push or commit unless a `[lead]` message says so.
```

Role instructions and default tasks:

| Role | Role instructions | Default task |
|---|---|---|
| analyzer | Read-only analysis. Map structure, languages/frameworks, entry points, build/test/run commands, dependencies, architecture and data flow, conventions (CLAUDE.md, linters), risks and tech debt. Write only under `.agents/<ID>/`. | Produce a project overview report for the current directory. |
| tester | Find or set up the test runner, write focused tests, run them. Report each failure with command, output excerpt, suspected cause and file:line. Do not change production code unless told. | Run the existing test suite and report results and coverage gaps. |
| reviewer | Read-only review for correctness, security, performance, error handling, tests and project conventions. Report findings as `severity — file:line — issue — suggested fix`. Write only under `.agents/<ID>/`. | Review the uncommitted changes (`git diff` and `git diff --staged`; if empty, the last commit). |
| developer | Implement the requested change in small steps, follow project conventions, run relevant tests/linters, then summarize changed files and how you verified them. | None — wait for a `[lead]` task. |
| documenter | Write and update documentation: README, setup/run guides, API and architecture docs, docblocks/comments, CHANGELOG. Match the project's existing doc style and language; verify every command, path and example against the code. Change only documentation and comments, never code behavior. Summarize which docs you changed and anything you could not verify. | Check the README and docs against the current code; fix what's missing or outdated. |

## 5. Start the teammate pane

```bash
# -d keeps focus on the lead pane so the user's typing doesn't land in the teammate
PANE=$("$MUX" split-window -d -h -t "$TARGET" -P -F '#{pane_id}' -c "$PWD")
if [ -n "$LEAD" ]; then
  # lead stays big on the left, teammates stack on the right
  "$MUX" select-layout -t "$LEAD" main-vertical 2>/dev/null
else
  "$MUX" select-layout -t agents tiled 2>/dev/null
fi
"$MUX" send-keys -t "$PANE" "claude --permission-mode acceptEdits \"Read .agents/$ID/brief.md and follow it exactly.\"" Enter
echo "$ID $PANE $(date +%F' '%T)" >> .agents/registry.txt
echo "STATE: starting" > ".agents/$ID/status.md"
```

Notes:
- The launch line uses only double quotes, no `$` or single quotes inside, so it runs the same in PowerShell (psmux default shell), bash and zsh.
- If `split-window -P -F` is not supported by the installed psmux, split without them, then get the id with `"$MUX" display-message -p -t "{last}" '#{pane_id}'`; as a last resort use `"$MUX" new-window -d -t "$TARGET" -n "$ID" -P -F '#{pane_id}' -c "$PWD"` (the lead's own session, which can be `agents-2`, `agents-3`... next to a `Chef-2`, `Chef-3`... main window) and target the pane id it prints instead of `$PANE`.
- If the lead's window gets crowded (more than 3 teammates), ask the user whether to put the next one in its own window: `"$MUX" new-window -d -n "$ID" -P -F '#{pane_id}' -c "$PWD"`.

Wait ~5 seconds, then confirm it started:

```bash
"$MUX" capture-pane -p -t "$PANE" -S -30
```

If Claude shows a trust or permission prompt, read it and either answer (step 6) or ask the user. Then tell the user, in one or two lines: the teammate id, its role/task, the pane id, and how to watch it.

## 6. Controlling the teammate (lead playbook)

Look the pane up in `.agents/registry.txt` by id.

| Action | Command |
|---|---|
| Send an instruction | `"$MUX" send-keys -t "$PANE" -l "[lead] <message>"` then `"$MUX" send-keys -t "$PANE" Enter` (if `-l` is unsupported, drop it) |
| Check status | `cat .agents/$ID/status.md` |
| Read results | Read `.agents/$ID/report.md` |
| See the screen | `"$MUX" capture-pane -p -t "$PANE" -S -80` |
| Answer a permission prompt | Capture the pane first; approve with `send-keys -t "$PANE" Enter` (selects the highlighted "Yes") only when the action matches what the user asked for — otherwise ask the user |
| Interrupt | `"$MUX" send-keys -t "$PANE" Escape` |
| Stop | `"$MUX" send-keys -t "$PANE" -l "/exit"` + `Enter`, then `"$MUX" kill-pane -t "$PANE"` and mark the line in `registry.txt` as `stopped` |
| List teammates | `cat .agents/registry.txt` and `"$MUX" list-panes -t agents -F '#{pane_id} #{pane_current_command}'` |

Rules for the lead:
- Keep messages single-line; put long instructions in a file (`.agents/$ID/task-<n>.md`) and send `[lead] Read .agents/<ID>/task-<n>.md and do it.`
- Poll `status.md` rather than the screen; capture the pane only when status is stale or `blocked`.
- Relay teammate results to the user as a short summary with a link to `report.md`; don't paste whole reports.
- Never send instructions the user hasn't sanctioned (pushes, deletes, deployments).

## 7. Fallback — no tmux/psmux found

Tell the user in one line that no multiplexer was found (`psmux` on Windows, `tmux` elsewhere), so the teammate runs inside this session.

- If there is no task ("No task yet"), ask for one now — an in-session agent can't sit idle.
- Build the same brief text as in step 4 (minus the `[lead]`/pane parts) and launch it with the **Agent** tool:
  - `subagent_type`: `Explore` for analyzer (pure read-only search), otherwise `general-purpose`
  - `description`: `<role> teammate`
  - `prompt`: the brief, including the task and "write your full report to `.agents/<ID>/report.md` and return a short summary"
  - `run_in_background: true` for long tasks, so the user can keep working
- Send follow-ups with **SendMessage** to the returned agent id. Keep the same `.agents/<ID>/` files so the workflow matches the multiplexer mode.
