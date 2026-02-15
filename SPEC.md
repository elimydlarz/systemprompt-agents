# V0 Build Spec: SSH-First Remote Dev Box for Claude Code

## 1. Scope
Ship a practical V0 that gives one user a persistent remote machine on Google Cloud with:
1. Claude Code CLI preinstalled and runnable.
2. GitHub CLI authenticated from a secret.
3. Repository cloned and checked out automatically.
4. Direct SSH as the primary access path to a real terminal.
5. Optional browser-rendered SSH access via Cloudflare Tunnel + Access.
6. Reproducible provisioning via Terraform.

## 2. V0 Principles
1. Single-user first, not multi-tenant.
2. One VM and one persistent workspace disk.
3. Secure enough for internet use with network allowlists and SSH key auth.
4. Minimize moving parts and avoid control-plane complexity.

## 3. Deliverables
1. Terraform configuration to provision:
   - VPC and subnet
   - Static external IP
   - Firewall rules for SSH
   - Service account for VM
   - VM instance with startup script
2. Startup script that:
   - Installs system dependencies (`git`, `tmux`, `gh`, `node`, `openssh-server`)
   - Installs Claude Code CLI via npm package
   - Creates a dedicated dev user and workspace directory
   - Hardens SSH (`PasswordAuthentication no`, `PermitRootLogin no`)
   - Auto-attaches SSH logins to `tmux` session `dev`
   - Optionally pulls GitHub token from Secret Manager and runs `gh auth login`
   - Clones target repository and checks out a branch/ref
   - Optionally runs `cloudflared` tunnel service using token from Secret Manager
3. Operator docs with deploy/run/teardown commands.

## 4. Functional Requirements

### 4.1 Provisioning
1. `terraform apply` creates a working VM from scratch.
2. Startup script is idempotent for reboots.
3. VM receives static public IP.

### 4.2 Developer Environment
1. `claude` is available in PATH.
2. `gh` is available in PATH.
3. `tmux` session named `dev` auto-starts.
4. Workspace root defaults to `/workspace`.

### 4.3 GitHub & Repo Flow
1. If a GitHub token secret is configured, VM authenticates `gh` automatically.
2. Repo clone occurs on boot when `repo_url` is provided.
3. Repo ref checkout occurs when `repo_ref` is provided.
4. User can commit/push from terminal without extra machine setup.

### 4.4 Web Terminal
1. Browser access is provided by Cloudflare browser-rendered SSH (optional).
2. Browser session lands on the same SSH shell environment as normal SSH clients.
3. Terminal reconnect preserves shell state via `tmux`.
4. Browser path must not rely on fake terminal emulation outside SSH/PTTY semantics.

## 5. Security Requirements (V0)
1. Direct SSH ingress is restricted by configurable CIDR allowlist.
2. Browser SSH access, when enabled, is gated by Cloudflare Access policy.
3. GitHub token is sourced from Secret Manager when provided.
4. VM service account has only required access (Secret Manager accessor when used).
5. Cloudflare tunnel token is sourced from Secret Manager when browser SSH is enabled.

## 6. Non-Goals (V0)
1. Multi-user session orchestration.
2. Browser-native terminal multiplexing independent of SSH.
3. Full zero-trust web SSO gateway in initial cut.
4. Automated lifecycle scheduler (start/stop windows).

## 7. Acceptance Criteria
1. New environment deploys in a single `terraform apply`.
2. Running the generated `gcloud compute ssh ...` command opens a shell.
3. Running `claude --version` succeeds in terminal.
4. Running `gh auth status` succeeds when secret is configured.
5. Repository exists under `/workspace/<repo-name>` after boot when configured.
6. Reconnecting SSH keeps shell history and running tools via `tmux`.
7. If Cloudflare browser SSH is enabled, browser session can open SSH terminal successfully.

## 8. Implementation Notes
1. Use this as the build contract for V0.
2. Next iteration can add HTTPS + SSO fronting and per-session machine orchestration.
