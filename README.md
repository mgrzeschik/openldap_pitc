# openldap-pitc

Rocky Linux openldap + argon2 / pw-sha2 / lastbind modules, built in Copr
for EL9 and EL10 from one SRPM, based on the Rocky `r10s` spec (`UPSTREAM_TAG`).
The upstream spec has `%bcond servers 0`; `openldap.pitc.spec` turns it on,
so `openldap-servers` is built on both targets.

```
.gitlab-ci.yml              daily upstream check, bump, SRPM test, Copr build
.copr/Makefile              SRPM entry point (Copr make_srpm and the CI job)
ci/check-upstream.sh        newest tag per Rocky line vs. UPSTREAM_TAG
ci/notify-issue.sh          open a GitLab issue (once) for new versions
scripts/prepare-sources.sh  fetch upstream tag + sources into _work/SOURCES
scripts/bump-upstream.sh    set UPSTREAM_TAG to the newest tag, commit, push
openldap.pitc.spec          our additions; %include's the upstream spec
UPSTREAM_TAG                pinned upstream tag (one line)
```

## First setup
    PUSH=0 scripts/bump-upstream.sh        # fills UPSTREAM_TAG
    make -f .copr/Makefile srpm outdir=$PWD/srpm
    mock -r rocky+epel-9-x86_64  srpm/openldap-*.src.rpm
    mock -r alma+epel-10-x86_64  srpm/openldap-*.src.rpm

## GitLab setup
See the header of `.gitlab-ci.yml`: one project access token
(`GITLAB_TOKEN`) and one pipeline schedule.

## Copr
Two ways, selected with `COPR_MODE` in `.gitlab-ci.yml`:

- `webhook` (default): Copr package of type SCM, clone URL = this GitLab
  repo, build method make_srpm, subdirectory and spec empty, auto-rebuild
  on. Add the GitLab webhook URL from the Copr project's
  Settings > Integrations to this project's Settings > Webhooks (push
  events). Copr must be able to reach and clone this GitLab instance.
- `cli`: the pipeline builds the SRPM and uploads it with copr-cli. Works
  when Copr cannot reach this GitLab. Needs the `COPR_CONFIG` file variable;
  don't configure the webhook then, or every push builds twice.

Enable EL9 and EL10 EPEL chroots in the Copr project (libsodium is in EPEL).

## Build hooks: native vs. legacy
`openldap.pitc.spec` runs the contrib build/install after upstream's
`%build`/`%install` via native `%build -a`/`%install -a` on rpm >= 4.20, and
via `__spec_build_post`/`__spec_install_post` hooks on older rpm. EL9
(rpm 4.16) and EL10 (rpm 4.19) both use the legacy path. Once every target
has rpm >= 4.20, delete the block marked LEGACY and the `%if`/`%endif` around
the `-a` sections at the end of the spec.
