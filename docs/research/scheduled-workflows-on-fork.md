# Whether GitHub runs scheduled workflows on the Fork

Research for [issue #29](https://github.com/urquiaernesto/Onion/issues/29). All sources checked on 2026-11-30.

Each fact is marked **Verified** (read in a GitHub primary source, or observed on the Fork through the API) or **Inferred** (my reasoning, not stated by GitHub).

## Answer

A weekly `schedule` workflow will run on the Fork, but not unattended forever.

- The fork-time disabling does not block it today: Actions is enabled on the Fork and every workflow is `active`.
- The 60-day inactivity rule does apply: the Fork is a public repository, and GitHub disables scheduled workflows in a public repository after 60 days without repository activity. While the migration is producing commits this never triggers. If the Fork goes quiet for two months, the check stops silently, which is exactly when a check on Upstream matters most.
- GitHub does not document what counts as "repository activity", so no keepalive can be called guaranteed from the documentation alone.
- A disabled workflow is re-enabled with `gh workflow enable`, the REST `enable` endpoint, or the Actions tab.

## What GitHub documents

### Scheduled workflows are disabled by default when a public repository is forked

**Verified.** "To prevent unnecessary workflow runs, scheduled workflows may be disabled automatically. When a public repository is forked, scheduled workflows are disabled by default. In a public repository, scheduled workflows are automatically disabled when no repository activity has occurred in 60 days."
Source: <https://docs.github.com/en/actions/how-tos/manage-workflow-runs/disable-and-enable-workflows>

**Verified.** The API has a distinct workflow state for it. REST lists `state` as one of `active`, `deleted`, `disabled_fork`, `disabled_inactivity`, `disabled_manually`. The GraphQL `WorkflowState` enum describes `DISABLED_FORK` as "The workflow was disabled by default on a fork."
Sources: <https://docs.github.com/en/rest/actions/workflows>, GraphQL introspection of `WorkflowState` on `api.github.com`.

**Inferred.** The rule is worded as something that happens at the moment of forking, to the scheduled workflows the fork inherits. GitHub does not say whether a scheduled workflow added to a fork later starts disabled. The state must be checked after the workflow first lands on `main` (see "Checks to run" below).

### Scheduled workflows are disabled after 60 days without repository activity

**Verified.** "In a public repository, scheduled workflows are automatically disabled when no repository activity has occurred in 60 days."
Source: <https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule>

**Verified.** The matching state is `disabled_inactivity`, described in GraphQL as "The workflow was disabled for inactivity in the repository."

**Verified.** The rule is scoped to public repositories; both statements say "In a public repository". The Fork is public (`visibility: public` from `GET /repos/urquiaernesto/Onion`).

### What counts as "repository activity" is not documented

**Verified (as an absence).** Neither page defines "repository activity". A search of the `github/docs` repository for "no repository activity" returns only the two passages quoted above (the reusable `data/reusables/actions/scheduled-workflows-disabled.md` and the `schedule` note). No GitHub changelog entry defining it was found.

**Inferred.** A commit pushed to the Fork counts; this is the plain reading and the commonly reported behaviour, but GitHub does not state it. Whether these count is unknown: a run of the scheduled workflow itself, an issue or comment, a `workflow_dispatch` run, or a call to the `enable` endpoint on a workflow that is already active. Do not rely on any of them as a keepalive without testing.

### How a disabled workflow is re-enabled

**Verified.** Three first-party routes, all on <https://docs.github.com/en/actions/how-tos/manage-workflow-runs/disable-and-enable-workflows> and <https://docs.github.com/en/rest/actions/workflows>:

- GitHub CLI: `gh workflow enable WORKFLOW` (name, ID or file name).
- REST: `PUT /repos/{owner}/{repo}/actions/workflows/{workflow_id}/enable`, which "Enables a workflow and sets the state of the workflow to active."
- Web: Actions tab, select the workflow, **Enable workflow**.

**Inferred.** A workflow can re-enable itself only while it still runs, so a self-enabling step is not a recovery mechanism. Re-enabling has to come from outside the disabled workflow: a person, an agent session, or a different event-triggered workflow.

### Other documented limits on `schedule`

**Verified**, all from <https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule>:

- "This event will only trigger a workflow run if the workflow file exists on the default branch", and "Scheduled workflows will only run on the default branch." The workflow must be merged to `main` of the Fork.
- "The `schedule` event can be delayed during periods of high loads of GitHub Actions workflow runs. High load times include the start of every hour. If the load is sufficiently high enough, some queued jobs may be dropped." Pick a minute away from `:00`. A weekly job that is dropped is lost for a week.

## State of the Fork on 2026-11-30

**Verified** with read-only `gh` calls.

| Check | Result |
| --- | --- |
| `GET /repos/urquiaernesto/Onion` | `fork: true`, parent `OnionUI/Onion`, `visibility: public`, created 2026-11-29, last push 2026-11-30 |
| `GET /repos/urquiaernesto/Onion/actions/permissions` | `enabled: true`, `allowed_actions: all` |
| `GET /repos/urquiaernesto/Onion/actions/permissions/workflow` | `default_workflow_permissions: read` |
| `gh workflow list --all` | 7 workflows, all `active` |

The seven workflows are `build.yml`, `docs-deploy.yml`, `docs-test-deploy.yml`, `format.yml`, `pre-release.yml`, `tagged-release.yml` and `test.yml`. None of them has a `schedule` trigger, so the Fork has no scheduled workflow yet and none is in `disabled_fork` or `disabled_inactivity`.

**Inferred.** Because no inherited workflow is scheduled, the Fork gives no evidence of how `disabled_fork` behaves here; that state has simply never applied.

**Verified, and it affects the design.** The default `GITHUB_TOKEN` permission on the Fork is `read`. A workflow that opens an issue must declare `permissions: issues: write` itself, or creating the issue fails.

## What this means for the weekly Upstream check

**Inferred** recommendations, for the decision that waits on this ticket:

1. A weekly `schedule` workflow is viable. Add `workflow_dispatch` beside `schedule` so it can be run by hand and tested without waiting a week.
2. Declare `permissions: issues: write` (and `contents: read`) in the workflow.
3. Schedule it at an off-peak minute, not at the top of the hour.
4. Treat the 60-day rule as the real risk and make the failure visible instead of trusting an undocumented keepalive. Any session that starts work on the Fork can run `gh workflow list --all --repo urquiaernesto/Onion` and re-enable with `gh workflow enable` if the state is not `active`. A quiet Fork with a disabled check is otherwise indistinguishable from a quiet Upstream.

## Checks to run once the workflow exists

These cannot be answered from documentation and need the real workflow on `main`:

- After the first merge, confirm its state is `active` and not `disabled_fork`.
- After the first scheduled time passes, confirm a run with event `schedule` appears (`gh run list --workflow <file> --event schedule`).
