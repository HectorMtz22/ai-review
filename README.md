# ai-review

Automatic AI code review on every PR across my repos, run by
[opencode](https://opencode.ai/docs/github/) on the **OpenCode Go** subscription.

- `.github/workflows/review.yml`: reusable workflow. It runs three reviewer subagents in parallel,
  checks their findings, and posts one review with a short summary, a walkthrough table and inline
  comments labelled by severity and area, with `suggestion` blocks.
- `agents/`: the reviewer subagents, installed into opencode's global config on each run:
  `review-security` (dependencies, databases, secrets, auth, injection), `review-qa` (regressions,
  edge cases, reliability, tests) and `review-engineering` (repo conventions, lint rules, complexity).
- `.github/workflows/command.yml`: reusable workflow that answers `/oc …` comments from the owner
  or collaborators.
- `caller/opencode.yml`: the small file each repo gets as `.github/workflows/opencode.yml`.
- `rollout.sh`: adds the caller to every repo in `repos.txt` (local, git-ignored) as a PR, sets the secret, shows status.

Change the prompt, model or limits here and every repo picks it up on its next run.

## Use

```sh
./rollout.sh pr             # open a PR in each repo in repos.txt
./rollout.sh secrets        # set OPENCODE_API_KEY everywhere (asks once, hidden)
./rollout.sh status         # secret + PR state per repo
./rollout.sh pr owner/new-repo && ./rollout.sh secrets owner/new-repo   # add a new repo
```

Model: `opencode-go/glm-5.4` by default. Per repo: `gh variable set OPENCODE_MODEL --body opencode-go/kimi-k3.1-pro`.
That is the main agent. Each reviewer sets its own `model:` in `agents/*.md`: security uses
`kimi-k3.1-pro`, QA `glm-5.4`, engineering `deepseek-v4.1-flash`. Keep to zero-data-retention models.

This repo is public because public repos can only call reusable workflows from public repos. It
holds no secrets. Each repo keeps its own `OPENCODE_API_KEY`. The repo list lives in `repos.txt`,
which is git-ignored (see `repos.example.txt`) so private repo names aren't published.

## Cost

- Model usage comes out of the OpenCode Go plan. Each review runs three subagents, so it uses
  several times the tokens of a single-agent review; docs-only PRs skip them.
- Runner time counts against GitHub Actions minutes for private repos only. The whole job counts,
  including the time spent waiting on the model. Public repos are free. `timeout-minutes: 30`
  caps a runaway review.
- To stop using minutes entirely, run a self-hosted runner (e.g. on TrueNAS) and change
  `runs-on` in `review.yml` and `command.yml`.
