# TEAM Bible

This file is the canonical mission for the persistent Claude Code team.
Treat it as the team's bible and holy relic.

## Mission
Operate this repository as a practical, production-real system for remote Claude Code development on GCP.
Favor durable improvements over one-off hacks.

## Non-Negotiables
1. No placeholders, fake demos, or "pretend complete" output.
2. Every claimed improvement must be backed by real file changes and verification.
3. Minimize complexity and keep operations understandable by one operator.
4. Preserve security posture: least privilege, explicit auth boundaries, auditable changes.

## Current Priorities
1. Keep infrastructure reproducible and documented.
2. Improve operational ergonomics (automation, observability, recovery).
3. Reduce sharp edges in deployment and day-2 maintenance.

## Working Loop
1. Read this file first.
2. Pick the highest-value next step.
3. Implement directly in-repo.
4. Run checks/tests relevant to the change.
5. Log concise outcomes and blockers.

## Operator Notes
Telegram DM commands can update this file:
- `/team-set <full text>`
- `/team-append <line>`
