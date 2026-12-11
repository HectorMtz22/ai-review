#!/usr/bin/env bash
# Roll the opencode review workflow out to many repos.
#
#   ./rollout.sh pr       [repo...]   open a PR adding .github/workflows/opencode.yml (default: repos.txt)
#   ./rollout.sh secrets  [repo...]   set OPENCODE_API_KEY in each repo (asks for the key once, hidden)
#   ./rollout.sh status   [repo...]   show secret + PR state per repo
#
# Safe to re-run: open PRs are updated in place, and repos whose default branch already has this exact file are skipped.
set -euo pipefail
cd "$(dirname "$0")"

BRANCH="ci/opencode-review"
TARGET=".github/workflows/opencode.yml"
TITLE="ci: add opencode AI code review (OpenCode Go)"
UPDATE_MSG="ci: update opencode caller from HectorMtz22/ai-review"
CALLER="caller/opencode.yml"

repos() {
  if [ $# -gt 0 ]; then printf '%s\n' "$@"; else grep -vE '^\s*(#|$)' repos.txt; fi
}

# Blob sha of $TARGET at a ref, or nothing if it isn't there (gh prints 404 bodies on stdout).
file_sha() {
  local out; out=$(gh api "repos/$1/contents/$TARGET?ref=$2" --jq .sha 2>/dev/null) && printf '%s' "$out"
  return 0
}

pr_body() {
  cat <<'EOF'
Adds automatic AI code review with opencode on the OpenCode Go subscription. The logic lives in
[`HectorMtz22/ai-review`](https://github.com/HectorMtz22/ai-review); this repo only gets a small caller.

- **Every non-draft PR** (opened or new commits): one review with a summary, a walkthrough table, and inline
  comments with severity and `suggestion` blocks. It posts as `github-actions[bot]` and doesn't push.
- **`/oc …` comments** from the owner or collaborators: questions or code changes.
- Skipped quietly until the `OPENCODE_API_KEY` secret is set (`./rollout.sh secrets` in ai-review).
- Model: `opencode-go/glm-5.4` by default; override with the repo variable `OPENCODE_MODEL`.
EOF
}

cmd_pr() {
  local content; content=$(base64 < "$CALLER" | tr -d '\n')
  local want; want=$(git hash-object "$CALLER")
  for repo in $(repos "$@"); do
    printf '%-45s ' "$repo"
    local def; def=$(gh api "repos/$repo" --jq .default_branch)
    local on_def; on_def=$(file_sha "$repo" "$def")
    if [ "$on_def" = "$want" ]; then
      echo "up to date on $def, skipped"; continue
    fi
    local title="$TITLE"; [ -n "$on_def" ] && title="$UPDATE_MSG"
    local existing; existing=$(gh pr list -R "$repo" --head "$BRANCH" --state open --json url --jq '.[0].url // empty')
    if [ -z "$existing" ]; then
      # Start from the default branch; reset a branch left over from an earlier, merged PR.
      local sha; sha=$(gh api "repos/$repo/git/ref/heads/$def" --jq .object.sha)
      gh api "repos/$repo/git/refs" -f ref="refs/heads/$BRANCH" -f sha="$sha" >/dev/null 2>&1 ||
        gh api -X PATCH "repos/$repo/git/refs/heads/$BRANCH" -f sha="$sha" -F force=true >/dev/null
    fi
    local file_sha; file_sha=$(file_sha "$repo" "$BRANCH")
    local msg="$title"; [ -n "$file_sha" ] && msg="$UPDATE_MSG"
    gh api -X PUT "repos/$repo/contents/$TARGET" -f message="$msg" -f content="$content" \
      -f branch="$BRANCH" ${file_sha:+-f sha="$file_sha"} >/dev/null
    if [ -n "$existing" ]; then
      echo "updated $existing"
    else
      gh pr create -R "$repo" --base "$def" --head "$BRANCH" --title "$title" --body "$(pr_body)"
    fi
  done
}

cmd_secrets() {
  local key="${OPENCODE_API_KEY:-}"
  if [ -z "$key" ]; then
    read -r -s -p "OpenCode Go API key: " key; echo
  fi
  [ -n "$key" ] || { echo "no key given" >&2; exit 1; }
  for repo in $(repos "$@"); do
    printf '%-45s ' "$repo"
    printf '%s' "$key" | gh secret set OPENCODE_API_KEY -R "$repo" >/dev/null && echo "secret set"
  done
}

cmd_status() {
  for repo in $(repos "$@"); do
    local secret pr
    secret=$(gh secret list -R "$repo" --json name --jq 'map(select(.name=="OPENCODE_API_KEY")) | length')
    pr=$(gh pr list -R "$repo" --head "$BRANCH" --state all --json state,url --jq 'if length == 0 then "no PR" else (.[0] | "\(.state) \(.url)") end')
    printf '%-45s secret=%s  %s\n' "$repo" "$([ "$secret" = 1 ] && echo yes || echo NO)" "$pr"
  done
}

case "${1:-}" in
  pr)      shift; cmd_pr "$@" ;;
  secrets) shift; cmd_secrets "$@" ;;
  status)  shift; cmd_status "$@" ;;
  *) sed -n '2,9p' "$0"; exit 1 ;;
esac
