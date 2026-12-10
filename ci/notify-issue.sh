#!/bin/bash
# Open a GitLab issue in this project unless an open issue with the same
# title exists. Needs GITLAB_TOKEN (project access token, scope "api");
# without it the message only goes to the job log.
# Usage: notify-issue.sh <title> <body-file>
set -Eeuo pipefail
TITLE=${1:?usage: $0 <title> <body-file>}
BODY=${2:?usage: $0 <title> <body-file>}

if [ -z "${GITLAB_TOKEN:-}" ]; then
  echo "NOTICE (no GITLAB_TOKEN set, no issue opened): $TITLE"
  exit 0
fi

api="$CI_API_V4_URL/projects/$CI_PROJECT_ID/issues"
exists=$(curl -fsS -G --header "PRIVATE-TOKEN: $GITLAB_TOKEN" \
  --data-urlencode "state=opened" --data-urlencode "search=$TITLE" --data-urlencode "in=title" \
  "$api" | jq --arg t "$TITLE" '[.[] | select(.title == $t)] | length')
if [ "$exists" != 0 ]; then
  echo "Issue already open: $TITLE"
  exit 0
fi

curl -fsS -o /dev/null --request POST --header "PRIVATE-TOKEN: $GITLAB_TOKEN" \
  --data-urlencode "title=$TITLE" \
  --data-urlencode "description@$BODY" \
  --data-urlencode "labels=openldap-update" \
  "$api"
echo "Opened issue: $TITLE"
