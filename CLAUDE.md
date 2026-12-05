## Agent skills

### Issue tracker

GitHub Issues on the fork `urquiaernesto/Onion` (never upstream `OnionUI/Onion`). See `docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.

### Docker

Docker down is never a blocker: run `colima start` (context `colima`), then the Docker builds and tests. See `docs/agents/docker.md`.
