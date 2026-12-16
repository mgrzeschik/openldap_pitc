#!/bin/bash
# Stage a new upstream tag for review:
#   1. put the new UPSTREAM_TAG on $STAGING_BRANCH and push it
#      (GitLab webhook on that branch -> Copr staging build)
#   2. open a merge request $STAGING_BRANCH -> default branch, assigned to
#      $MR_ASSIGNEES, who get GitLab's notification email
# Merging the MR pushes the default branch -> Copr production build.
#
# Usage: ci/stage-update.sh <new-tag> [report.md]
# Env:   GITLAB_TOKEN    project access token (Developer, api + write_repository)
#        STAGING_BRANCH  default: staging
#        MR_ASSIGNEES    GitLab usernames, comma-separated (assignee + reviewer)
#        COPR_STAGING_URL, COPR_URL   optional links for the MR description
#        CI_*            GitLab predefined variables
set -Eeuo pipefail
trap 'echo "ERROR: line ${LINENO}: \"${BASH_COMMAND}\" failed" >&2' ERR

NEW=${1:?usage: $0 <new-tag> [report.md]}
REPORT=${2:-}
: "${GITLAB_TOKEN:?GITLAB_TOKEN is not set}"
STAGING=${STAGING_BRANCH:-staging}
TARGET=${CI_DEFAULT_BRANCH:?}
API="$CI_API_V4_URL/projects/$CI_PROJECT_ID"
api() { curl -fsS --header "PRIVATE-TOKEN: $GITLAB_TOKEN" "$@"; }

git config user.name  "openldap-bump-bot"
git config user.email "openldap-bump-bot@${CI_SERVER_HOST}"
git remote set-url origin "${CI_SERVER_PROTOCOL}://oauth2:${GITLAB_TOKEN}@${CI_SERVER_URL#*://}/${CI_PROJECT_PATH}.git"
git fetch --quiet origin "+refs/heads/$TARGET:refs/remotes/origin/$TARGET"
have_staging=0
if git fetch --quiet origin "+refs/heads/$STAGING:refs/remotes/origin/$STAGING" 2>/dev/null; then
  have_staging=1
fi

staged=""
[ "$have_staging" = 1 ] && staged=$(git show "origin/$STAGING:UPSTREAM_TAG" | head -n1 | tr -d '[:space:]')

open_mr=$(api -G "$API/merge_requests" \
  --data-urlencode state=opened \
  --data-urlencode "source_branch=$STAGING" \
  --data-urlencode "target_branch=$TARGET" | jq -r '.[0].iid // empty')

if [ "$staged" = "$NEW" ]; then
  if [ -n "$open_mr" ]; then
    echo "$NEW is already staged, merge request !$open_mr is open. Nothing to do."
  else
    echo "$NEW is on $STAGING but no merge request is open (closed without merge?)."
    echo "Not reopening it. Delete the branch $STAGING to stage $NEW again."
  fi
  exit 0
fi

# 1. staging branch
if [ -n "$open_mr" ]; then
  # Review in progress: keep any fixes made on the staging branch, add the
  # newer tag on top.
  git checkout -q -B "$STAGING" "origin/$STAGING"
  force=""
else
  # New review cycle: start fresh from the default branch.
  git checkout -q -B "$STAGING" "origin/$TARGET"
  force="--force"
fi
echo "$NEW" > UPSTREAM_TAG
git commit -q -m "Rebase on $NEW" UPSTREAM_TAG
git push --quiet $force origin "$STAGING"
echo "Pushed $NEW to $STAGING (${force:-fast-forward})"

# 2. merge request
title="openldap: rebase on $NEW"
desc=$(mktemp)
{
  echo "New upstream tag \`$NEW\` (previously \`$(git show "origin/$TARGET:UPSTREAM_TAG" | head -n1 | tr -d '[:space:]')\` on \`$TARGET\`)."
  echo
  echo "- Pushing \`$STAGING\` triggered the Copr **staging** build${COPR_STAGING_URL:+: $COPR_STAGING_URL}"
  echo "- Merging this MR triggers the Copr **production** build${COPR_URL:+: $COPR_URL}"
  echo
  echo "Check the staging build before merging. Fixes for the new upstream can be pushed to \`$STAGING\`."
  if [ -n "$REPORT" ] && [ -f "$REPORT" ]; then echo; cat "$REPORT"; fi
} > "$desc"

if [ -n "$open_mr" ]; then
  api -o /dev/null --request PUT "$API/merge_requests/$open_mr" \
    --data-urlencode "title=$title" --data-urlencode "description@$desc"
  echo "Updated merge request !$open_mr"
  exit 0
fi

users=()
for u in ${MR_ASSIGNEES//,/ }; do
  id=$(api -G "$CI_API_V4_URL/users" --data-urlencode "username=$u" | jq -r '.[0].id // empty')
  if [ -n "$id" ]; then users+=("$id"); else echo "WARNING: GitLab user '$u' not found" >&2; fi
done
[ "${#users[@]}" -gt 0 ] || echo "WARNING: no MR_ASSIGNEES set, nobody gets an assignment email" >&2

args=(--data-urlencode "source_branch=$STAGING" --data-urlencode "target_branch=$TARGET"
      --data-urlencode "title=$title" --data-urlencode "description@$desc"
      --data-urlencode "remove_source_branch=false")
for id in "${users[@]}"; do
  args+=(--data-urlencode "assignee_ids[]=$id" --data-urlencode "reviewer_ids[]=$id")
done
iid=$(api --request POST "$API/merge_requests" "${args[@]}" | jq -r '.iid')
echo "Opened merge request !$iid"
