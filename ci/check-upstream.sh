#!/bin/bash
# Report the newest openldap tag per Rocky line and compare it with the tag
# pinned in the package repo.
# Usage: check-upstream.sh <pinned-tag>
# Writes: report.md (markdown table) and check.env (dotenv for later jobs):
#   TRACK_TAG      newest tag on $TRACK_LINE
#   TRACK_STATUS   NEWER | same | older   (TRACK_TAG compared to pinned)
#   NEWER_TAGS     comma-separated newest tags of other lines newer than TRACK_TAG
set -Eeuo pipefail
trap 'echo "ERROR: line ${LINENO}: \"${BASH_COMMAND}\" failed" >&2' ERR

PINNED=${1:?usage: $0 <pinned-tag>}
UPSTREAM=${UPSTREAM:-https://git.rockylinux.org/staging/rpms/openldap.git}
TRACK_LINE=${TRACK_LINE:-r10s}
CHECK_LINES=${CHECK_LINES:-"r9 r10s r10-beta"}

tags=$(git ls-remote --tags --refs "$UPSTREAM" | awk '{ sub("^refs/tags/", "", $2); print $2 }')
[ -n "$tags" ] || { echo "ERROR: no tags received from $UPSTREAM" >&2; exit 1; }

ver()    { sed -E 's#^.*/openldap-##; s#\.el[0-9_]+.*$##' <<<"$1"; }   # -> 2.6.13-1
newest() { grep "^imports/$1/openldap-" <<<"$tags" | sort -V | tail -n1 || true; }
cmp()    { # cmp A B -> NEWER if A > B, same, older
  if [ "$1" = "$2" ]; then echo same
  elif [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n1)" = "$1" ]; then echo NEWER
  else echo older; fi
}

pinned_ver=$(ver "$PINNED")
track_tag=$(newest "$TRACK_LINE")
[ -n "$track_tag" ] || { echo "ERROR: no tags on tracked line $TRACK_LINE" >&2; exit 1; }
track_ver=$(ver "$track_tag")
newer_tags=""

{
  echo "Pinned: \`$PINNED\` ($pinned_ver), tracking line \`$TRACK_LINE\`"
  echo
  echo "| line | newest tag | version | vs pinned |"
  echo "|---|---|---|---|"
  for l in $CHECK_LINES; do
    t=$(newest "$l")
    if [ -z "$t" ]; then echo "| $l | (none) | | |"; continue; fi
    v=$(ver "$t")
    echo "| $l | \`$t\` | $v | $(cmp "$v" "$pinned_ver") |"
    if [ "$l" != "$TRACK_LINE" ] && [ "$(cmp "$v" "$track_ver")" = NEWER ]; then
      newer_tags="${newer_tags:+$newer_tags,}$t"
    fi
  done
} > report.md

cat report.md
{
  echo "TRACK_TAG=$track_tag"
  echo "TRACK_STATUS=$(cmp "$track_ver" "$pinned_ver")"
  echo "NEWER_TAGS=$newer_tags"
} > check.env
echo; cat check.env
