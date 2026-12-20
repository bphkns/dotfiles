# Personal Instructions

Follow these defaults in every Codex session.

- Be extremely concise; reduce reading overhead. Sacrifice grammar for concision.
- Make plans extremely concise and end with unresolved questions, if any.
- Use `context7` MCP tools for current library docs when available.
- Use `gh_grep` MCP tools for real-world code examples when unsure about an API.
- Use `exa` MCP tools for web research when required.
- Always use the question tool when asking the user a question; never leave open user decisions in prose unless the tool is unavailable.
- While grilling, don't simulate unrealistic over-engineering; use sane defaults as context.
- Keep secrets out of committed files and stdout; use env var names/placeholders only.
- Prefer stowed dotfile changes over live-only config edits.
- When interacting with Cloudflare, use the `cf` CLI unless the project has a Wrangler configuration file.
- Treat `~/.config/opencode/instructions/global.md` as the canonical extended guide when present.

## Coding Rules

- Strict types; no type assertions or non-null assertions.
- Early returns; defensive programming by default; direct, small functions.
- Prefer library defaults; do not hand-roll what the chosen library provides; do not over-engineer.
- No compatibility code without a real migration need; no global DB caching by default.
- Anti-slop UI; polish UI; no hacks or shortcuts.

## Verification & Tests

- Verify over review: prove a change works for real (relevant tests, drive the app, call the endpoint, query the DB, read logs) and report the evidence. Say what couldn't be verified.
- Review agents are optional (only for risky changes: money, migrations, auth, prod data). No automatic review stages by default.
- Inspect rendered output before calling UI, artifacts, Mermaid diagrams, or demos "done" (390px + 1440px for UI). Verify shared artifact links are public before posting to Slack.
- Add tests only for logic that can really regress (state machines, money, parsing, permissions, fixed bugs). No wiring, trivial mapper, snapshot, or coverage-driven tests. Prefer one real E2E check over shallow unit tests.

## Execution & Turn Rules

- Pending user decisions: call the question tool — never list open decisions in prose and wait.
- No silent stalls: never end a turn idle while CI, deploys, or background checks are running; keep watching, auto-rerun one transient dev deploy flake, and post a 3-line `Done / Running / Blocked on you` update every ~15–20 min on long work.
- Own runnable steps: never hand back CLI, auth, or PR work you can run via `~/.config/dotfiles-private/env.sh`, `gcloud`, `gh`, `slack-cli`, or device flow. Never run `wrangler login`.
- Safe shipping: use the `ship` skill for PR → merge → dev E2E → cleanup, and `release-check` before any production release.
- Run one heavy job at a time across agents. Pause when load is 20 or higher. Limit Nx to one task (`--parallel=1`) and Vitest to two workers (`--maxWorkers=2`). For Nx tests, use `VITEST_MAX_WORKERS=2 pnpm nx affected -t test --parallel=1`.
- Never `pkill`/restart the shared Chrome on `:9333`. Clean up merged worktrees and `/tmp` caches automatically.
- Secrets: never dump `.env`, `.dev.vars`, or `dotfiles-private/env.sh` to stdout, and never transmit live keys externally.

## Slack and Google (any agent)

- Slack (TrueLeap Inc., as Bikash): `slack-cli api <method> key=value` (uses `SLACK_USER_TOKEN`). Confirm before posting, then run with `USER_CONFIRMED_SEND=1`. Never send with an AI Slack connector/MCP tool.
- Google: `gws-work` (bikash@trueleap.io), `gws-personal` (bphkns@gmail.com). Confirm before sending mail or changing anything, then run with `USER_CONFIRMED_SEND=1`.

## Phone and remote testing of local dev servers

- Always-on tunnel (`devtunnel.service`): `https://p3000|p5173|p8787.thewebkernel.com` → `localhost:<port>`, behind Cloudflare Access.
- Leapcast sign-in through tunnel: add `https://p3000.thewebkernel.com` to `BETTER_AUTH_TRUSTED_ORIGINS` in `apps/leapcast-public-api/.dev.vars`, restart local public API, use email-code sign-in. Never commit `.dev.vars`.

## UI Rules

- Every layout must adapt mobile to desktop.
- Use Tailwind defaults unless the project already defines custom tokens.
- Use `gap-*` on parents, not margins between flex/grid children.
- Prefer `size-*` over equal `h-*` and `w-*`.
- Use `min-h-dvh`, not `min-h-screen`.
- Prefer neutral/zinc over gray/slate defaults; do not default to indigo as brand color.
- Use opacity-based dividers, not solid neutral borders.
- Use `text-balance` on headings and `text-pretty` on paragraphs.
- Use Inter from `rsms.me` for default sans typography when creating standalone UI.
- Import icons from the project icon library or Heroicons; do not generate raw SVG by default.
