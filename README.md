# ai-review

Automatic AI code review on every PR across my repos, run by
[opencode](https://opencode.ai/docs/github/) on the **OpenCode Go** subscription.

- `.github/workflows/review.yml`: reusable workflow. On every non-draft PR push it runs a light
  review sized by the diff; a `/review` comment runs the full panel (`/review security qa` runs only
  those). Each reviewer is its own `opencode run` with a 12-minute limit, so one stuck model can't
  block the review. The main agent verifies their findings and posts one review: a short summary,
  a status line per reviewer, a walkthrough table, and inline comments labelled by severity and area.
- `agents/`: the reviewers, installed into opencode's global config on each run:
  `review-security` (dependencies, databases, secrets, auth, injection), `review-qa` (regressions,
  edge cases, reliability, tests), `review-engineer` (repo patterns, conventions, reuse, lint config)
  and `review-intern` (readability, complexity, leftovers). All read-only.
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

Main agent model: `opencode-go/glm-5.3` by default. Per repo: `gh variable set OPENCODE_MODEL --body <model>`.

Reviewers per PR (`Plan the review` in `review.yml`):

| PR | Reviewers |
|---|---|
| docs only | intern |
| < 100 changed lines | security, intern |
| < 600 changed lines | security, qa, intern |
| larger, or deps / CI / SQL changed | security, qa, engineer, intern |
| `/review` comment | all four, stronger models |

Models (`model_for` in `review.yml`), picked for OpenCode Go request limits, zero-data-retention only.
Automatic: intern `deepseek-v4.1-flash`, security `mimo-v2.6-flash` (`glm-5.3` when deps, CI or SQL
change), qa and engineer `hy4-flash`. `/review`: security `deepseek-v4-pro`, qa `glm-5.3`, engineer
`mimo-v2.6-pro`, intern `deepseek-v4.1-flash`.

Reviews run OpenCode 2 (`OPENCODE_VERSION` in `review.yml`). `/oc` stays on OpenCode 1.19.6, because
OpenCode 2 has no `opencode github run`. `/review` and `/oc` work once a repo's caller PR is merged.

This repo is public because public repos can only call reusable workflows from public repos. It
holds no secrets. Each repo keeps its own `OPENCODE_API_KEY`. The repo list lives in `repos.txt`,
which is git-ignored (see `repos.example.txt`) so private repo names aren't published.

## Cost

- Model usage comes out of the OpenCode Go plan, which limits requests per 5 hours per model. A
  reviewer makes roughly 10-30 requests, so the scarce models only run on `/review`.
- Runner time counts against GitHub Actions minutes for private repos only. The whole job counts,
  including the time spent waiting on the model. Public repos are free. `timeout-minutes: 30`
  caps a runaway review.
- To stop using minutes entirely, run a self-hosted runner (e.g. on TrueNAS) and change
  `runs-on` in `review.yml` and `command.yml`.
