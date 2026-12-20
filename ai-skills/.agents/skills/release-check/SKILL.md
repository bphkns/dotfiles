---
name: release-check
description: >-
  Production release preflight gate before triggering leapcast-production.yml or
  any production deploy. Audits commits since the last prod tag for default-off
  flag UI leaks, held PRs/manual device checks, required prod flags/KV/secrets/
  webhooks/backfills, and recent dev errors, then asks for go/no-go via the
  question tool. Use whenever the user asks to "/release-check", check prod
  readiness, or release to production.
---

# Production Release Preflight (`release-check`)

Always run this gate *before* dispatching `leapcast-production.yml` or touching
production. Never deploy to production until the user confirms go/no-go.

## 1. Diff Against Live Production

1. Fetch `origin/main` and tags (`git fetch origin --tags`).
2. Identify the latest `leapcast-prod-*` tag (and verify live prod Worker
   version messages via `wrangler deployments status --env production` with
   `~/.config/dotfiles-private/env.sh` sourced — never `wrangler login`).
3. List every commit and PR between the live prod SHA and `origin/main`
   (`git log --oneline <prod-sha>..origin/main`).

## 2. Default-Off Flag UI Leak Audit

Inspect all frontend/UI diffs (`apps/leapcast-public/`, `libs/leapcast-stream/`,
`apps/leapcast-live/`) in `<prod-sha>..origin/main`:
- Check every new sidebar item, nav link, tab, button, banner, dialog, or route.
- Verify that every gated feature is truly invisible (and has no broken links or
  empty cards) when new prod Flagship flags are OFF.
- Explicitly list **any** UI visible to prod users with default-off flags.

## 3. Held PRs & Pending Manual Checks

Check open PRs, release notes, and recent dev checks for:
- Changes waiting on a real-device check (iPhone/Android/Safari/Zoom/live stream).
- Work explicitly marked hold / do-not-release / separate-rollout.
- Unmerged follow-up fixes or pending Devin Review bugs on recently merged PRs.

## 4. Production Prerequisites

Check every migration, flag, binding, secret, webhook, and backfill required by
`<prod-sha>..origin/main`:
- **Flagship flags:** verify live values with `wrangler flagship flags get`
  (never assume from docs/notes).
- **KV / banners / CMS content:** check `BANNER_KV` or synced content keys.
- **Secrets / OAuth / webhooks:** confirm required prod secrets or
  `client_webhooks` rows exist before rollout.
- **Data backfills / migrations:** note any destructive migration, lock timeout
  risk, or post-release backfill (e.g., chat/history import).
- **Separate deploys:** note if `leapcast-live`, `ori-api`, `leapcast-mcp`, or
  `leapcast-desktop` must ship right after the release tag.

## 5. Dev Health Check

1. Check recent `deploy-dev.yml` runs for `<prod-sha>..origin/main` — confirm the
   release candidate SHA deployed cleanly on dev.
2. Check dev logs/telemetry for new errors introduced since the last prod tag.

## 6. Report & Gate

Present one compact 5-row summary table:

| Check | Status | Details |
|---|---|---|
| Release range | ... | `<last-tag>` → `<target-sha>` (`N` commits) |
| Default-off UI leaks | Pass / Risk / Blocker | ... |
| Held / device checks | Pass / Risk / Blocker | ... |
| Prod prerequisites | Pass / Risk / Blocker | ... |
| Dev health | Pass / Risk / Blocker | ... |

Then **stop and call the question tool** (`ask_question` / `AskUserQuestion`) to
ask for explicit go / hold / fix-first before triggering any production workflow.
