# openldap-pitc

Rocky Linux openldap + argon2 / pw-sha2 / lastbind modules, built in Copr
for EL9 and EL10 from one SRPM, based on the Rocky `r10s` spec (`UPSTREAM_TAG`).
The upstream spec has `%bcond servers 0`; `openldap.pitc.spec` turns it on,
so `openldap-servers` is built on both targets.

```
.gitlab-ci.yml              daily upstream check -> staging branch + merge request
.copr/Makefile              SRPM entry point for Copr (make_srpm)
ci/check-upstream.sh        newest tag per Rocky line vs. UPSTREAM_TAG
ci/stage-update.sh          push new tag to the staging branch, open/update the MR
ci/notify-issue.sh          open a GitLab issue (once) for newer tags on other lines
scripts/prepare-sources.sh  fetch upstream tag + sources into _work/SOURCES
scripts/bump-upstream.sh    manual: set UPSTREAM_TAG to the newest tag, commit, push
openldap.pitc.spec          our additions; %include's the upstream spec
UPSTREAM_TAG                pinned upstream tag (one line)
```

## First setup
    PUSH=0 scripts/bump-upstream.sh        # fills UPSTREAM_TAG
    make -f .copr/Makefile srpm outdir=$PWD/srpm
    mock -r rocky+epel-9-x86_64  srpm/openldap-*.src.rpm
    mock -r alma+epel-10-x86_64  srpm/openldap-*.src.rpm

## Update flow
1. A scheduled pipeline compares the newest tag on `TRACK_LINE` with
   `UPSTREAM_TAG` on the default branch.
2. If it is newer, the pipeline commits it to the `staging` branch and
   pushes. The GitLab webhook for `staging` makes Copr build it in the
   staging project.
3. The pipeline opens a merge request `staging` -> default branch, assigned
   to `MR_ASSIGNEES` (GitLab sends them an email). If a newer tag arrives
   while the MR is open, it is added on top of `staging` and the MR updated;
   fixes pushed to `staging` are kept.
4. Merging the MR pushes the default branch; its webhook makes Copr build
   the production project.

An MR closed without merging is not reopened for the same tag; delete the
`staging` branch to stage it again.

## GitLab setup
- CI/CD variable `GITLAB_TOKEN` (masked, protected): project access token
  of this project, role Developer, scopes `api` and `write_repository`.
- `MR_ASSIGNEES` in `.gitlab-ci.yml`: GitLab usernames of the reviewers.
- Pipeline schedule (Build > Pipeline schedules), e.g. `17 6 * * *`,
  Europe/Zurich, on the default branch.
- Optional, for an email address without a GitLab account:
  Settings > Integrations > Emails on push, recipients = that address,
  branches = all (the staging push then mails it).

## Copr setup
Two Copr projects, each with one SCM package `openldap`:

| Copr project | committish | GitLab webhook branch filter |
|---|---|---|
| `openldap-staging` | `staging` | `staging` |
| `openldap` | `main` (default branch) | `main` |

Package settings in both: clone URL = this GitLab repo, build method
make_srpm, subdirectory and spec empty, auto-rebuild on. Enable the EL9 and
EL10 EPEL chroots (libsodium is in EPEL).

In GitLab, add two webhooks (Settings > Webhooks): the URL from each Copr
project's Settings > Integrations (GitLab), trigger "Push events" with the
branch filter from the table. Copr must be able to reach and clone this
GitLab instance.

## Build hooks: native vs. legacy
`openldap.pitc.spec` runs the contrib build/install after upstream's
`%build`/`%install` via native `%build -a`/`%install -a` on rpm >= 4.20, and
via `__spec_build_post`/`__spec_install_post` hooks on older rpm. EL9
(rpm 4.16) and EL10 (rpm 4.19) both use the legacy path. Once every target
has rpm >= 4.20, delete the block marked LEGACY and the `%if`/`%endif` around
the `-a` sections at the end of the spec.
