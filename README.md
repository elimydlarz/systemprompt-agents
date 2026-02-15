# Claude Remote Dev Box (V0)

This repo provisions a single-user remote development machine on Google Cloud for Claude Code CLI and GitHub workflows.

## What You Get
1. One Ubuntu VM with static IP.
2. Preinstalled `claude`, `gh`, `git`, `tmux`, and `openssh-server`.
3. Real SSH terminal as the primary access path.
4. Optional browser-rendered SSH via Cloudflare Tunnel + Access.
5. Optional boot-time GitHub auth from Secret Manager.
6. Optional boot-time repo clone and ref checkout.

## Project Layout
1. `/Users/elimydlarz/projects/claude-code-cli-web/SPEC.md`: V0 build contract.
2. `/Users/elimydlarz/projects/claude-code-cli-web/infra/terraform`: Terraform stack.
3. `/Users/elimydlarz/projects/claude-code-cli-web/infra/terraform/scripts/startup.sh.tpl`: VM bootstrap script.

## Deploy
Follow `/Users/elimydlarz/projects/claude-code-cli-web/infra/terraform/README.md`.

## Persistent Team Agent
This repo now includes a persistent single-flight Claude Code team supervisor:
1. Canonical mission file: `/Users/elimydlarz/projects/claude-code-cli-web/TEAM.md`.
2. Daemon script: `/Users/elimydlarz/projects/claude-code-cli-web/team/supervisor.mjs`.
3. Telegram DM control path (allowlisted user only).
4. Setup and operations: `/Users/elimydlarz/projects/claude-code-cli-web/team/README.md`.
