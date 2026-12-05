# Issue tracker: GitHub

Issues and specs for this repo live as GitHub issues. Use the `gh` CLI for all operations.

## Which repo

Issues live on the fork **`urquiaernesto/Onion`** (`origin`). `upstream` is `OnionUI/Onion`, which is read-only for us: never create issues, labels or PRs there. `gh repo set-default` already points at the fork; if in doubt, pass `--repo urquiaernesto/Onion` explicitly.

## Conventions

- **Create an issue**: `gh issue create --title "..." --body "..."`. Use a heredoc for multi-line bodies.
- **Check the citations first**: run the body through `.github/scripts/check-citations.sh` (stdin or a file) before `gh issue create`; it fails on any cited repo file GitHub does not have. Cite a file only once it is on `main` or on a pushed branch.
- **Read an issue**: `gh issue view <number> --json number,title,body,labels,comments`.
- **List issues**: `gh issue list --state open --json number,title,body,labels,comments --jq '[.[] | {number, title, body, labels: [.labels[].name], comments: [.comments[].body]}]'` with appropriate `--label` and `--state` filters.
- **Make an issue a sub-issue of a parent**: `gh issue create --parent <parent> ...`, or `gh issue edit <parent> --add-sub-issue <child>` afterwards (`gh` 2.94+). Older `gh`: `gh api --method POST repos/<owner>/<repo>/issues/<parent>/sub_issues -F sub_issue_id=<child-db-id>` (database id, as in **Blocking** below). Without sub-issues, put `Part of #<parent>` at the top of the child body.
- **Comment on an issue**: `gh issue comment <number> --body "..."`
- **Apply / remove labels**: `gh issue edit <number> --add-label "..."` / `--remove-label "..."`
- **Close**: `gh issue close <number> --comment "..."`

Infer the repo from `git remote -v`; `gh` does this automatically when run inside a clone.

## Changing `main`

- Every change reaches `main` through a PR with a green `ci`. Branch protection enforces it for administrators too, so a direct push is refused.
- Merge a documentation PR in the session that opened it, as soon as its `ci` is green. A docs PR left open collides with the next one in `GLOSSARY.md`.
- Open a PR with `gh pr create --head <branch>`, which does not need the branch checked out in a worktree. T3's PR tool does need it.

## Pull requests as a triage surface

**PRs as a request surface: no.** _(Set to `yes` if this repo treats external PRs as feature requests; `/triage` reads this flag.)_

When set to `yes`, PRs run through the same labels and states as issues, using the `gh pr` equivalents:

- **Read a PR**: `gh pr view <number> --comments` and `gh pr diff <number>` for the diff.
- **List external PRs for triage**: `gh api --paginate 'repos/{owner}/{repo}/pulls?state=open' --jq '.[] | select(.author_association | IN("OWNER","MEMBER","COLLABORATOR") | not) | {number, title, author: .user.login, author_association, labels: [.labels[].name]}'`.
- **Comment / label / close**: `gh pr comment`, `gh pr edit --add-label`/`--remove-label`, `gh pr close`.

GitHub shares one number space across issues and PRs, so a bare `#42` may be either: resolve with `gh pr view 42` and fall back to `gh issue view 42`.

## When a skill says "publish to the issue tracker"

Create a GitHub issue.

## When a skill says "fetch the relevant ticket"

Read it as in **Read an issue** above.

## Waves and Port tickets

Used by `/implement-spec` on the migration spec (#33). The reasons are in that spec's comment "Change of rhythm".

- **Integration branch**: `integration/wave-<N>`, cut from `main`. It has one draft pull request against `main`, titled `Wave <N>: <what its Ports share>`, whose body says `Part of #33` and lists the Ports merged so far. It stays a draft until the Wave's device session ticket.
- **Ticket branch**: `ticket/<number>-<slug>`, cut from the tip of the integration branch.
- **Implementer**: the orchestrator starts one per ticket and hands it `implementer-brief.md` with the ticket's number and the Wave's. The brief is the implementer's whole procedure, from the worktree to the report.
- **`ci` before the merge**: the implementer runs every local check first, then pushes the ticket branch once and opens a draft pull request from it against the integration branch. `ci` runs on every pull request, whatever its base. The ticket is ready to merge when that run is green. This is the only proof of the complete build: see `dev-environment.md`. Ports that land on the integration branch meanwhile reach the ticket through the orchestrator's stack, not through another push of the implementer's.
- **Budget of runs**: every push to a pull request starts a full `ci` run, and too many runs in one afternoon make GitHub switch Actions off on the Fork. A push to a pull request cancels its own run still in progress, so the last push is the one that counts; spend pushes on finished work.
- **Landing a stack**: the orchestrator lands the tickets that are ready together as a stack. The first ticket branch merges the tip of the integration branch, each next one merges the branch before it, and each is pushed once, so every ticket gets its `ci` run at the same time. When all are green they merge in stack order, each a plain merge with no new run of its own. Each merge pushes the integration branch, and the Wave's run it supersedes is cancelled: the last one is the run that counts.
- **Merge**: one merge commit per ticket, `gh pr merge <pr> --merge --subject "Merge ticket #<number>: <what it does>"`, then delete the ticket branch.
- **Close**: close the ticket by hand as soon as the Wave's pull request has a green `ci` run that contains its merge: `gh issue close <number> --comment "..."`, naming the merge commit and the run. Closing keywords are no use here: GitHub acts on them only at a merge into `main`, and the tickets a Port blocks must not wait for the device session.

## Wayfinding operations

Used by `/wayfinder`. The **map** is a single issue with **child** issues as tickets.

- **Map**: a single issue labelled `wayfinder:map`, holding the Notes / Decisions-so-far / Fog body. `gh issue create --label wayfinder:map`.
- **Child ticket**: an issue linked to the map as a GitHub sub-issue (see **Make an issue a sub-issue of a parent**). Where sub-issues aren't enabled, add the child to a task list in the map body and put `Part of #<map>` at the top of the child body. Labels: `wayfinder:<type>` (`research`/`prototype`/`grilling`/`task`). Once claimed, the ticket is assigned to the driving dev.
- **Blocking**: GitHub's **native issue dependencies**, the canonical, UI-visible representation. Add an edge with `gh api --method POST repos/<owner>/<repo>/issues/<child>/dependencies/blocked_by -F issue_id=<blocker-db-id>`, where `<blocker-db-id>` is the blocker's numeric **database id** (`gh api repos/<owner>/<repo>/issues/<n> --jq .id`, _not_ the `#number` or `node_id`). GitHub reports `issue_dependencies_summary.blocked_by` (open blockers only, the live gate). Where dependencies aren't available, fall back to a `Blocked by: #<n>, #<n>` line at the top of the child body. A ticket is unblocked when every blocker is closed.
- **Frontier query**: list the map's open children (`gh issue list --state open`, scoped to the map's sub-issues / task list), drop any with an open blocker (`issue_dependencies_summary.blocked_by > 0`, or an open issue in the `Blocked by` line) or an assignee; first in map order wins.
- **Claim**: `gh issue edit <n> --add-assignee @me`, the session's first write.
- **Resolve**: `gh issue comment <n> --body "<answer>"`, then `gh issue close <n>`, then append a context pointer (gist + link) to the map's Decisions-so-far.
