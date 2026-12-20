---
name: ship
description: >-
  End-to-end PR shipping workflow: pre-PR verification, CI wait, safe merge,
  dev deploy watch with auto-rerun, post-merge dev E2E verification, and
  automatic worktree/temp cleanup. Use whenever the user asks to "/ship", raise
  a PR, merge (or admin-merge) and check dev, or ship a finished branch.
---

# Ship PR & Verify on Dev

Run the full PR-to-dev-verified loop without stalling or skipping cleanup. Never
deploy to production unless explicitly asked (use `release-check` first for
prod).

## 1. Pre-PR Gate

1. Confirm a clean working tree (`git status --short`). Never merge or push with
   uncommitted conflict fixes or stray scratch files.
2. Run affected checks for touched packages (`lint`, `typecheck`, `format:check`,
   `build`, `test`) one heavy job at a time. Use `--parallel=1` for Nx and
   `--maxWorkers=2` for Vitest. For Nx tests, set `VITEST_MAX_WORKERS=2` on
   the command. Pause when load is 20 or higher.
3. If UI files changed:
   - Confirm `impeccable` and relevant `better-*` skills were applied.
   - Inspect real rendered screenshots at `390px` and `1440px` (each supported
     theme) with realistic data.
4. Draft the PR description with a `## Verification` section citing exact
   commands, outputs, DB/endpoint/browser proof, and anything not verified.
   (Write `--body-file` before calling `gh pr create`.)

## 2. PR & CI Gate

1. Push the branch and open the PR. For a draft PR, add the `run-ci` label
   *before* pushing.
2. Wait for **all** required CI checks (`Format`, `Lint`, `Typecheck`, `Build`,
   `Test`, `Verification`) to complete green.
3. Never merge while checks are pending, queued, or missing. Never `--squash` a
   `main`-into-branch sync PR (use `--merge`).

## 3. Merge & Dev Deploy Watch (Anti-Stall)

1. Merge (`gh pr merge --admin` only when user asked for admin merge; `agent-guard`
   enforces clean tree + green CI).
2. Immediately watch `deploy-dev.yml` for the merged SHA.
3. If a transient dev deploy fails (e.g., Worker startup flake or downstream
   timeout waiting for Core), rerun failed jobs once automatically (`gh run rerun --failed`).
4. **Never end a turn idle while CI or `deploy-dev.yml` is running.** Keep
   watching or set a timer/PR watch, and send a 3-line status update on each
   phase transition (or every ~15–20 min on long runs):
   - **Done:** ...
   - **Running:** ...
   - **Blocked on you:** none (or use the question tool if a choice is needed)

## 4. Post-Merge Dev E2E Verification

1. For Wrangler checks, load private env cleanly (`set -a; . ~/.config/dotfiles-private/env.sh; set +a`). Never run `wrangler login`.
2. Confirm the live dev Worker runs `deploy-<merged-sha>` (`wrangler deployments status`).
3. Drive the real user flow on dev end-to-end (use a sealed browser instance;
   never restart or `pkill` the shared Chrome on `:9333`).
4. Open and inspect every screenshot or rendered artifact (including Mermaid
   diagrams and web pages) before reporting done.
5. Before posting any Slack update or artifact link, confirm the link is public
   (not private) and get explicit user confirmation before running
   `USER_CONFIRMED_SEND=1 slack-cli ...`.

## 5. Automatic Cleanup

Do not wait to be asked:
1. Remove merged temporary worktrees (`git worktree remove` and `git worktree prune`).
2. Kill only background processes started by this task (by PID).
3. Remove stale scratch files and Node compile caches this task created in `/tmp`.

## 6. Final Report

Report concisely:
- **Shipped:** PR URL, merged SHA, live dev deploy status.
- **Verified:** exact checks/E2E steps run and what was observed (+ anything unverified).
- **Open decisions:** if anything needs the user's call, invoke the question tool
  instead of listing open questions in prose.
