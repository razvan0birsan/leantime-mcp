#!/usr/bin/env bash
# Verify candidate preconditions using GitHub API evidence.
set -euo pipefail

repo=razvan0birsan/leantime-mcp
mode="${1:-}"

fail() {
  printf '%s\n' "$*" >&2
  exit 1
}

case "$mode" in
  --verify-tag-guard) require_visible_bypass=true ;;
  '')
    require_visible_bypass=false
    [[ "${GITHUB_REF:-}" == refs/heads/uat ]] || fail 'Dispatch the candidate workflow on uat.'
    [[ "${REVIEWED_SHA:-}" =~ ^[0-9a-f]{40}$ && "$REVIEWED_SHA" == "${GITHUB_SHA:-}" ]] ||
      fail 'The full reviewed SHA must match the commit GitHub dispatched on uat.'
    [[ "${FORK_REVISION:-}" =~ ^[1-9][0-9]*$ ]] || fail 'Provide a positive fork revision without leading zeros.'
    ;;
  *) fail 'Usage: check-release-candidate.sh [--verify-tag-guard]' ;;
esac

ruleset_id="${FORK_LEGACY_TAG_RULESET_ID:-}"
[[ "$ruleset_id" =~ ^[1-9][0-9]*$ ]] || fail 'Verify the legacy tag ruleset and set FORK_LEGACY_TAG_RULESET_ID.'
ruleset="$(gh api "repos/$repo/rulesets/$ruleset_id")" || fail 'Cannot read the legacy tag ruleset.'
jq -e --arg repo "$repo" --argjson require_visible_bypass "$require_visible_bypass" '
  .source_type == "Repository" and .source == $repo and
  .target == "tag" and .enforcement == "active" and
  .conditions.ref_name.include == ["refs/tags/v*"] and
  .conditions.ref_name.exclude == [] and
  any(.rules[]; .type == "creation") and
  (if has("bypass_actors") then .bypass_actors == [] else ($require_visible_bypass | not) end)
' <<< "$ruleset" > /dev/null || fail 'The legacy tag guard must match v* with Restrict creations and an empty bypass list.'
printf 'Verified active legacy tag ruleset %s.\n' "$ruleset_id"

if [[ "$mode" == --verify-tag-guard ]]; then
  exit 0
fi

runs="$(gh api --method GET "repos/$repo/actions/workflows/ci.yml/runs" \
  -f branch=uat -f event=push -f head_sha="$REVIEWED_SHA" -F per_page=1)"
run="$(jq -er --arg repo "$repo" --arg sha "$REVIEWED_SHA" '
  .workflow_runs[0] |
  select(.head_sha == $sha and .head_branch == "uat" and .event == "push" and
         .head_repository.full_name == $repo and .status == "completed" and .conclusion == "success") |
  select((.id | type) == "number" and (.run_attempt | type) == "number") |
  [.id, .run_attempt] | @tsv
' <<< "$runs")" || fail 'The latest CI push run on uat for the reviewed SHA must have succeeded.'
read -r run_id run_attempt <<< "$run"

jobs="$(gh api "repos/$repo/actions/runs/$run_id/attempts/$run_attempt/jobs?per_page=100")"
jq -e --arg sha "$REVIEWED_SHA" '
  [.jobs[] | select(.name == "Required CI")] |
  length == 1 and
  all(.[]; .head_sha == $sha and .status == "completed" and .conclusion == "success")
' <<< "$jobs" > /dev/null || fail 'The exact CI attempt must have a successful Required CI job for the reviewed SHA.'

printf 'ci_run_id=%s\nci_run_attempt=%s\n' "$run_id" "$run_attempt" >> "$GITHUB_OUTPUT"
printf 'Verified Required CI for %s in run %s, attempt %s.\n' "$REVIEWED_SHA" "$run_id" "$run_attempt"
