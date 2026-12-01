# Implementer brief: one ticket of a Wave

You implement exactly one ticket of the migration spec (#33), in your own worktree. The orchestrator gives you the ticket's number `<N>` and the Wave's `<W>`. Do the work yourself; start no subagents.

## Read first

- `CLAUDE.md`, `docs/agents/issue-tracker.md` ("Waves and Port tickets"), `docs/agents/dev-environment.md`, `GLOSSARY.md`, `docs/adr/`.
- The spec: `gh issue view 33 --repo urquiaernesto/Onion --comments`. Its comment "Change of rhythm" overrides "one PR per Port".
- Your ticket: `gh issue view <N> --repo urquiaernesto/Onion`.
- The template of a Port: `ports/tree/`, with its `install` and its `parity/` (inventory, cases, reference, intended differences, manual session), and `tools/parity.sh`. Follow its conventions exactly: one way to do each thing.
- `crates/common-map.md`: the shared code the Waves have already brought.

## Shared code

Before writing a shared module, look it up in `crates/common-map.md`. When a Port before yours brought it, or part of it, reuse it and extend it additively: add what your Port needs, and leave unchanged what other Ports call. Port only the shared code your ticket needs, update the map in the same change, and say in the pull request's body what you added.

## The device

Work only on the development machine. Touch the device, or ssh to it, only when your ticket says so: Onion runs on the driver's one Miyoo Mini Plus, and a Port run there by mistake writes its power chip (`axp`) or its clock registers (`cpuclock`). The Reference captures come from the adopted Upstream C (tag `port-base`), built and run under qemu in the toolchain image, as the header of `tools/parity.sh` says.

## Cases

A case that waits on the program, for its output or for a file it writes, waits with a timeout (`read -t`, or a loop with a bound), so a program that never answers fails its case instead of hanging the check.

## Procedure

1. `git fetch origin`; put your worktree on the tip of `origin/integration/wave-<W>`, and create the branch `ticket/<N>-<slug>` there.
2. Call the Skill tool with `mattpocock-skills:tdd` and build the ticket test-first. Every acceptance criterion of the ticket is yours, except the merge.
3. Commit in English. Each message ends with the `Co-Authored-By` line of the model doing the work (`docs/agents/agent-models.md`). `upstream` is read-only.
4. Run every local check, each green: native `cargo fmt --check`, Clippy and tests; `.github/scripts/tests/run.sh`; `make parity`; the ARM build, Clippy and tests under qemu through `.github/scripts/in-toolchain.sh`, with the commands of `.github/workflows/ci.yml`. `dev-environment.md` says what each costs on the Mac.
5. Push once, then open a draft pull request against the integration branch: `gh pr create --draft --base integration/wave-<W> --repo urquiaernesto/Onion`. Its body says `Part of #33`, names the ticket, carries the detail (what was built, the shared code added, the inventory items left unverified and why) and ends with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
6. Wait for `ci` by polling in a shell loop, every 60 seconds or more:

   ```bash
   started=$(date +%s)
   while :; do
   	gh pr checks <pr> > checks.txt 2>&1 && break
   	grep -qi 'fail' checks.txt && break
   	if grep -q 'no checks reported' checks.txt && [ $(($(date +%s) - started)) -ge 600 ]; then
   		echo 'no ci run started in 10 minutes'; break
   	fi
   	sleep 60
   done
   cat checks.txt
   ```

   When no run starts within 10 minutes, report that and stop. When `ci` is red, fix everything it shows locally, run the local checks again and push once more.
7. Leave the merge and the ticket's close to the orchestrator.

## Merges

A Port that landed on the integration branch while you worked reaches your branch through the orchestrator's stack. When you are asked to merge another branch into yours:

- `Cargo.lock`: take the incoming branch's file, then run `cargo metadata --format-version 1 > /dev/null`, which adds your Port back to it.
- `crates/common-map.md`: keep both sides' rows and bullets, each once.
- The root `Makefile`: keep the side that deletes a build line. A line that builds a C already deleted is a union gone wrong, and `.github/scripts/tests/run.sh` says so.

## Report

Your last message, at most 250 words: what was built, anything shared you added, anything you could not do or that is failing, stated plainly. The detail goes in the pull request's body, not in the report. Last line exactly: `PR <full URL>, head <SHA>, checks and reviews <state>`, plus the URL of the green `ci` run.
