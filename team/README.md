# Persistent Claude Code Team (Single-Flight)

This implements one persistent Claude Code worker that continuously executes against `TEAM.md`.
`TEAM.md` is treated as the canonical mission and can be updated by Telegram DM.

## What This Does
1. Maintains one Claude session ID in `.team/state.json`.
2. Runs repeated iterations against `TEAM.md` every `TEAM_INTERVAL_SECONDS`.
3. Accepts DM commands from one allowlisted Telegram user only.
4. Stores execution logs under `.team/logs/`.

## Telegram Security Model
1. Private chat only (`chat.type == private`).
2. Exact user allowlist (`TEAM_TELEGRAM_ALLOWED_USER_ID`).
3. Any other sender is ignored.

## Setup
1. Copy env template:
```bash
cp /workspace/claude-code-cli-web/team/.env.example /workspace/claude-code-cli-web/team/.env
```
2. Create Telegram bot with BotFather.
3. DM the bot once (`/start`) from your account.
4. In BotFather, disable group usage (`/setjoingroups -> Disable`) to keep it DM-only.
5. Resolve your Telegram user ID:
```bash
curl -s "https://api.telegram.org/bot<YOUR_TOKEN>/getUpdates"
```
6. Set in `/workspace/claude-code-cli-web/team/.env`:
   - `TEAM_TELEGRAM_TOKEN`
   - `TEAM_TELEGRAM_ALLOWED_USER_ID`
7. Start locally:
```bash
cd /workspace/claude-code-cli-web
node team/supervisor.mjs
```

## Install as systemd Service
```bash
sudo cp /workspace/claude-code-cli-web/team/systemd/claude-team.service /etc/systemd/system/claude-team.service
sudo systemctl daemon-reload
sudo systemctl enable --now claude-team.service
sudo systemctl status claude-team.service
```

## Telegram Commands
1. `/help`
2. `/status`
3. `/run`
4. `/pause`
5. `/resume`
6. `/team-show`
7. `/team-set <full TEAM.md content>`
8. `/team-append <line>`
9. `/directive <instruction for next run>`

Any non-command plain text DM is treated as a directive for the next run.

## Persistence and Continuation
1. `sessionId` is persisted in `.team/state.json`.
2. Each loop calls Claude with `--resume <sessionId>` when available.
3. Restarting the service continues the same Claude session lineage.

## Operations
1. Inspect state:
```bash
cat /workspace/claude-code-cli-web/.team/state.json
```
2. Inspect latest logs:
```bash
ls -1 /workspace/claude-code-cli-web/.team/logs | tail -n 20
```
