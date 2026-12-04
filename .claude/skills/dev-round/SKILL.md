---
name: dev-round
description: Run a multi-agent development round on Nen World. Use when the user asks for "rounds", parallel subagents, or a big batch of improvements across several areas. Covers picking themes, contract-first file ownership, agent briefs, integration, regression fixing and the round commit.
---

# Development round

One round means several parallel subagents, each owning a theme and its files, followed by integration by the main agent and one commit. Rounds so far are recorded in `git log` ("Round N: ...").

## 1. Pick themes (3–6)

- Start from the user's latest feedback, then the known-issues list (memory and the previous round's report).
- Mix the kinds of work: one deep system (e.g. Hatsu variety), one feel or polish pass (aura smoothness, animation), one UX/UI pass, one world or story item, and one tech item (performance, net).
- Each theme needs a concrete, testable outcome ("Tsumugi uses her Hatsu on clients, shown in net_spar screenshots"), not "improve X".

## 2. Contract-first ownership

- Assign every file that will change to **exactly one** agent. Shared files (`player.gd`, `story_director.gd`, `settings.gd`) get one owner; other agents ask through the contract.
- Before spawning, write the cross-agent contracts into each brief: new signals and method names with their signatures, data formats and net packet changes.
- Hot files that everyone touches (`project.godot`, `input_setup.gd`, `control_hints.gd`): the main agent applies those edits during integration.

## 3. Brief each agent (it knows nothing else)

Include:
- The goal and the player-facing outcome.
- The owned files, and the files it may read but not edit.
- The contracts it provides and consumes.
- The rules in CLAUDE.md (original content, Nen realism, visual polish, gotchas).
- How to verify: which unit tests and suites, new suite requirements, and that it must review its own screenshots.
- Hygiene: output to `mktemp -d`, delete PNGs after review, no repo scratch files, kill its godot processes, no commits, no summary files.
- What to report: what changed, test results with numbers, open issues.

Spawn the agents in one message so they run concurrently. While they work, don't edit their files.

## 4. Integrate

1. Read every report. Treat a claim as unverified until you have checked it.
2. Apply the hot-file edits. Run `godot --headless --path . --import`.
3. Run the full set (`game-tdd` skill): unit tests, batches A/B/C, the ordered story run, and the net_spar pair.
4. Regressions: diagnose the cause, and fix it yourself or with one focused fix agent that gets the failing logs and what has been ruled out. Re-run until clean.
5. Launch the game and play the round's headline features.

## 5. Commit

- `git add -A`, after checking `git status` for scratch files (`zz_*.gd`, `.uid` leftovers). Ask the user to delete any scratch files, since Claude can't `rm`.
- Message: `Round N: <headline features>`, then a blank line and short bullets per theme describing what the player gets. End with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Update the project memory: round status, known issues, next candidates.
- If the user keeps a features doc, update its status and timeline sections.

## Long sessions

- Run `caffeinate -d` in the background for the session and stop it afterwards.
- Keep the user posted with one short line per milestone.
- Watch disk space (`df -h /`) during long suite runs.
