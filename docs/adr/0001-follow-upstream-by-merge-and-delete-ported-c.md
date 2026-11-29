# Follow Upstream by merge, and delete the C of every ported program

The Fork replaces Upstream's C with Ports but keeps taking Upstream's changes, most of which land in shell scripts the Fork leaves untouched. A Sync is a `git merge` of `upstream/main` into the Fork's `main`, and the C of a program is deleted in the same change that lands its Port. Together these make git do the bookkeeping: it remembers how far the last Sync reached, untouched shell merges by itself, and an Upstream change to a ported program stops the merge with a modify/delete conflict that names the Port to revisit.

## Considered Options

- **Rebase the Fork onto Upstream.** Rejected: it rewrites the published history of a permanent Fork on every Sync, which moves every commit the Fork's tags and open branches point at.
- **Cherry-pick Upstream commits one by one.** Rejected: git no longer knows which Upstream commits the Fork already holds, so that list would have to be kept by hand.
- **Keep the C next to its Port.** Rejected: the merge then passes cleanly when Upstream changes a ported program, and nothing says the Port fell behind.

## Consequences

- A Sync pull request is merged with a merge commit, never squashed. A squash drops the second parent, so the next Sync would replay every Upstream commit again.
- A Sync is atomic: the pull request holds the merge and every change it forces on a Port, and lands only when each of those Ports has Parity again. Upstream often changes a script and the C it calls in one commit.
- The detector has a hole. `src/common` cannot be deleted until the last C program is ported, so an Upstream change there merges cleanly even when Ports already carry their own version of that logic. Every Sync reviews `src/common` changes by hand.
- The C of a ported program stays readable at the tag `port-base` and in the history.
