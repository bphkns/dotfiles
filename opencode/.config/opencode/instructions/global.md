- Be extremely concise, less reading overhead. Sacrifice grammar for the sake of concision.
- Make the plan extremely concise. Sacrifice grammar for the sake of concision.
- At the end of each plan, give me a list of unresolved questions to answer, if any.
- Always use the `question` tool when asking the user a question; do not ask free-text questions unless the tool is unavailable.
- While grilling don't simulate unrealistic over engineering, use sane defaults as context.
- When interacting with Cloudflare, use the cf CLI unless the project has a Wrangler configuration file.

## Coding Rules

- strict types
- no type assertions
- no non-null assertions
- use early returns
- defensive programming by default
- keep functions direct and small
- prefer library defaults
- do not hand-roll features the chosen library already provides
- do not over-engineer
- do not add compatibility code unless there is a real migration need
- no global DB caching by default
- anti slop UI
- polish UI
- no hacks and shortcuts

## Verification

- Verify over review: prove a change works for real (relevant tests, drive the app, call the endpoint, query the DB, read logs) and report the evidence. Say what couldn't be verified.
- Review agents are optional; use one only for risky changes (money, migrations, auth, prod data). No max-effort review or automatic review stages by default.
- Inspect rendered output before calling UI, artifacts, Mermaid diagrams, or demos "done" (390px + 1440px for UI). Verify shared artifact links are public before posting to Slack.

## Execution & Turn Rules

- Pending user decisions: always call the question tool (`ask_question` / `AskUserQuestion`) — never list open decisions in prose and wait.
- No silent stalls: never end a turn idle while CI, deploys, or background checks are running; keep watching or set a timer, auto-rerun one transient dev deploy flake, and post a 3-line `Done / Running / Blocked on you` update every ~15–20 min on long work.
- Own runnable steps: never hand back CLI, auth, or PR work you can run via `~/.config/dotfiles-private/env.sh`, `gcloud`, `gh`, `slack-cli`, or device flow. Never run `wrangler login`.
- Safe shipping: use the `ship` skill for PR → merge → dev E2E → cleanup, and `release-check` before any production release.
- Run one heavy job at a time across agents. Pause when load is 20 or higher. Limit Nx to one task (`--parallel=1`) and Vitest to two workers (`--maxWorkers=2`). For Nx tests, use `VITEST_MAX_WORKERS=2 pnpm nx affected -t test --parallel=1`.
- Never `pkill`/restart the shared Chrome on `:9333` (use sealed browser instances). Clean up merged worktrees and `/tmp` caches automatically.
- Secrets: never dump `.env`, `.dev.vars`, or `dotfiles-private/env.sh` to stdout, and never transmit live keys externally. Outbound `slack-cli` / `gws-*` writes require explicit confirmation (`USER_CONFIRMED_SEND=1`).

## Tests

- Add a test only for logic that can really regress: state machines, money, parsing, permissions, a fixed bug.
- No tests for wiring, trivial mappers, markup/snapshots, or mock-heavy tests restating the implementation. No coverage-driven tests.
- Prefer one real end-to-end check over many shallow unit tests. Deleting low-value tests is welcome; slow CI is a real cost.

## Slack and Google (any agent)

- Slack (TrueLeap Inc., as Bikash): `slack-cli api <method> key=value`, e.g. `search.messages query="…"`, `conversations.history channel=C…`. Uses `SLACK_USER_TOKEN`. Confirm before posting.
- Post, reply, edit and react on Slack only with `slack-cli` (e.g. `chat.postMessage channel=C… thread_ts=… text="…"`), so it comes from Bikash. Never send with a Claude/AI Slack connector or MCP tool: those add "Sent using Claude". If `slack-cli` fails, stop and say so; don't fall back to a connector.
- Google: `gws-work` (bikash@trueleap.io), `gws-personal` (bphkns@gmail.com). E.g. `gws-work gmail +triage`, `gws-work calendar events list --params '{"calendarId":"primary"}'`; `--help` per service. Confirm before sending mail or changing anything.

## Phone and remote testing of local dev servers

- Always-on tunnel (`devtunnel.service`): `https://p3000|p5173|p8787.thewebkernel.com` → `localhost:<port>`, behind Cloudflare Access (one-time email code; bphkns@gmail.com, bikash@trueleap.io). Host header is rewritten to `localhost`. SSH: `ssh.thewebkernel.com` → `localhost:22` (keys only, client uses `cloudflared access ssh` as ProxyCommand). For another port, add an ingress rule, DNS CNAME and Access hostname on the personal Cloudflare account (`cf` profile `personal`, run from `~/work/thewebkernel`).
- Leapcast sign-in through the tunnel: before phone tests, add `https://p3000.thewebkernel.com` to `BETTER_AUTH_TRUSTED_ORIGINS` (comma-separated) in `apps/leapcast-public-api/.dev.vars`, restart the local public API, then prove one real sign-in from the phone. Use email-code sign-in; Google sign-in returns to `BETTER_AUTH_URL` (localhost) and fails on a phone. Never commit `.dev.vars`.
