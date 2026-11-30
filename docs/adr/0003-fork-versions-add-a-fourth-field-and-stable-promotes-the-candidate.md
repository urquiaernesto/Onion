# Fork versions add a fourth field, and stable promotes the tested Candidate

OTA will read the Fork's releases, and `ota_update.sh` orders builds only by the part of the version before the first `-`, read as up to four numeric fields. A Fork build is therefore versioned as the numeric part of the adopted Upstream version plus a fourth field owned by the Fork: `4.4.0.1`, `4.4.0.2`, and `4.5.0.1` after a Sync to an Upstream `4.5.0`. Every Candidate takes the next number, and a stable release is the Candidate's own zip promoted without a rebuild, because the version is compiled into the programs and a rebuild would publish bytes that never ran on the device.

## Considered Options

- **A suffix, such as `4.4.0-fork.3`.** Rejected: OTA compares only `4.4.0`, so "newer" degrades to "different" and an older build is offered as an update.
- **The Fork's own numbering, such as `5.0.0`.** Rejected: it loses the link to the Upstream version a build contains and collides if Upstream reaches the same number.
- **Upstream's scheme: Candidates named `<version>-<short sha>`, stable rebuilt as `<version>`.** Rejected: stable would not be the artifact that passed the device session.
- **Publishing stable on the push of a `v*` tag, as the inherited workflow does.** Rejected: a Sync brings Upstream's new `v*` tags, and pushing them to the Fork would publish a release by accident.

## Consequences

- Stable versions skip the numbers of Candidates that failed their device session.
- The fourth field is three digits in OTA's comparison, so one Upstream version holds at most 999 Fork builds.
- The number lives on the `VERSION` line of the `Makefile`. A Sync that changes Upstream's version conflicts on that line, which is the cue to restart the fourth field at 1.
- Upstream's `-beta-<date>` label is not carried into Fork versions.
- A bad stable is fixed forward with the next number. Published releases are never deleted, and OTA offers no downgrade; recovery is the previous stable installed from the SD card.
