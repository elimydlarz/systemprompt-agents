#!/usr/bin/env bash
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

DEV_USER="${dev_user}"
WORKSPACE_DIR="${workspace_dir}"
REPO_URL="${repo_url}"
REPO_REF="${repo_ref}"
CLAUDE_NPM_PACKAGE="${claude_npm_package}"
GITHUB_TOKEN_SECRET_RESOURCE="${github_token_secret_resource}"
ENABLE_CLOUDFLARE_BROWSER_SSH="${enable_cloudflare_browser_ssh}"
CLOUDFLARE_TUNNEL_TOKEN_SECRET_RESOURCE="${cloudflare_tunnel_token_secret_resource}"
GIT_USER_NAME="${git_user_name}"
GIT_USER_EMAIL="${git_user_email}"

log() {
  echo "[$(date -Iseconds)] $*"
}

run_as_dev() {
  local cmd="$1"
  sudo -u "$DEV_USER" -H bash -lc "$cmd"
}

fetch_gcp_metadata() {
  local path="$1"
  curl -fsS -H "Metadata-Flavor: Google" "http://metadata.google.internal/computeMetadata/v1/$${path}"
}

fetch_secret_value() {
  local secret_resource="$1"
  local access_token payload

  access_token="$(fetch_gcp_metadata "instance/service-accounts/default/token" | jq -r '.access_token')"
  payload="$(curl -fsS \
    -H "Authorization: Bearer $${access_token}" \
    "https://secretmanager.googleapis.com/v1/$${secret_resource}:access" \
    | jq -r '.payload.data')"

  printf "%s" "$payload" | base64 -d
}

install_base_packages() {
  apt-get update
  apt-get install -y \
    apt-transport-https \
    ca-certificates \
    curl \
    git \
    gnupg \
    jq \
    lsb-release \
    openssh-server \
    tmux \
    unzip \
    wget
}

install_github_cli() {
  if command -v gh >/dev/null 2>&1; then
    return
  fi

  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    | dd of=/etc/apt/keyrings/githubcli-archive-keyring.gpg
  chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg

  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
    > /etc/apt/sources.list.d/github-cli.list

  apt-get update
  apt-get install -y gh
}

install_node() {
  if command -v node >/dev/null 2>&1; then
    local node_major
    node_major="$(node -v | sed -E 's/^v([0-9]+).*/\1/')"
    if [ "$node_major" -ge 20 ]; then
      return
    fi
  fi

  curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
  apt-get install -y nodejs
}

install_claude_cli() {
  if command -v claude >/dev/null 2>&1; then
    return
  fi

  npm install -g "$${CLAUDE_NPM_PACKAGE}"
}

ensure_dev_user() {
  if ! id -u "$DEV_USER" >/dev/null 2>&1; then
    useradd -m -s /bin/bash "$DEV_USER"
    usermod -aG sudo "$DEV_USER"
  fi

  mkdir -p "$WORKSPACE_DIR"
  chown "$DEV_USER:$DEV_USER" "$WORKSPACE_DIR"
}

configure_tmux_login() {
  local bashrc="/home/$${DEV_USER}/.bashrc"
  local marker="# auto-attach tmux for remote sessions"

  if ! grep -q "$marker" "$bashrc"; then
    cat >>"$bashrc" <<EOF

# auto-attach tmux for remote sessions
if command -v tmux >/dev/null 2>&1 && [ -n "$${SSH_CONNECTION:-}" ] && [ -z "$${TMUX:-}" ]; then
  tmux new-session -A -s dev -c $${WORKSPACE_DIR}
fi
EOF
    chown "$${DEV_USER}:$${DEV_USER}" "$bashrc"
  fi
}

configure_sshd() {
  install -d -m 0755 /etc/ssh/sshd_config.d
  cat >/etc/ssh/sshd_config.d/99-remote-dev.conf <<'EOF'
PasswordAuthentication no
PermitRootLogin no
PubkeyAuthentication yes
ChallengeResponseAuthentication no
EOF

  systemctl enable ssh
  systemctl restart ssh
}

configure_git_identity() {
  if [ -n "$GIT_USER_NAME" ]; then
    run_as_dev "git config --global user.name '$GIT_USER_NAME'"
  fi

  if [ -n "$GIT_USER_EMAIL" ]; then
    run_as_dev "git config --global user.email '$GIT_USER_EMAIL'"
  fi
}

configure_github_auth() {
  if [ -z "$GITHUB_TOKEN_SECRET_RESOURCE" ]; then
    return
  fi

  local github_token
  github_token="$(fetch_secret_value "$GITHUB_TOKEN_SECRET_RESOURCE")"

  if [ -z "$github_token" ]; then
    log "GitHub token secret was empty; skipping gh login."
    return
  fi

  sudo -u "$DEV_USER" -H env GH_TOKEN_VALUE="$github_token" bash -lc 'printf "%s" "$GH_TOKEN_VALUE" | gh auth login --hostname github.com --git-protocol https --with-token'
  run_as_dev "gh auth setup-git"
}

clone_or_update_repo() {
  if [ -z "$REPO_URL" ]; then
    return
  fi

  local repo_name repo_dir
  repo_name="$(basename "$${REPO_URL%.git}")"
  repo_dir="$${WORKSPACE_DIR}/$${repo_name}"

  if [ ! -d "$${repo_dir}/.git" ]; then
    run_as_dev "git clone '$REPO_URL' '$repo_dir'"
  else
    run_as_dev "git -C '$repo_dir' fetch --all --prune"
  fi

  if [ -n "$REPO_REF" ]; then
    run_as_dev "git -C '$repo_dir' checkout '$REPO_REF' || git -C '$repo_dir' checkout -b '$REPO_REF' 'origin/$REPO_REF'"
  fi

  run_as_dev "git -C '$repo_dir' pull --ff-only || true"
  ln -sfn "$repo_dir" "$${WORKSPACE_DIR}/current"
  chown -h "$DEV_USER:$DEV_USER" "$${WORKSPACE_DIR}/current"
}

configure_tmux_session() {
  run_as_dev "tmux start-server"
  run_as_dev "tmux has-session -t dev 2>/dev/null || tmux new-session -d -s dev -c '$WORKSPACE_DIR'"
}

install_cloudflared() {
  if [ "$ENABLE_CLOUDFLARE_BROWSER_SSH" != "true" ]; then
    return
  fi

  if command -v cloudflared >/dev/null 2>&1; then
    return
  fi

  local arch deb_url
  arch="$(dpkg --print-architecture)"

  case "$arch" in
    amd64)
      deb_url="https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64.deb"
      ;;
    arm64)
      deb_url="https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-arm64.deb"
      ;;
    *)
      log "Unsupported architecture for cloudflared: $arch"
      exit 1
      ;;
  esac

  curl -fsSL -o /tmp/cloudflared.deb "$deb_url"
  apt-get install -y /tmp/cloudflared.deb
  rm -f /tmp/cloudflared.deb
}

configure_cloudflared_tunnel() {
  if [ "$ENABLE_CLOUDFLARE_BROWSER_SSH" != "true" ]; then
    return
  fi

  if [ -z "$CLOUDFLARE_TUNNEL_TOKEN_SECRET_RESOURCE" ]; then
    log "Cloudflare browser SSH enabled but cloudflare_tunnel_token_secret_resource is empty."
    exit 1
  fi

  local tunnel_token
  tunnel_token="$(fetch_secret_value "$CLOUDFLARE_TUNNEL_TOKEN_SECRET_RESOURCE")"

  if [ -z "$tunnel_token" ]; then
    log "Cloudflare tunnel token secret was empty."
    exit 1
  fi

  install -d -m 0700 /etc/cloudflared
  printf "%s" "$tunnel_token" >/etc/cloudflared/tunnel-token
  chmod 0600 /etc/cloudflared/tunnel-token

  cat >/usr/local/bin/run-cloudflared-tunnel.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
token="$(cat /etc/cloudflared/tunnel-token)"
exec cloudflared tunnel run --token "$${token}"
EOF
  chmod 0700 /usr/local/bin/run-cloudflared-tunnel.sh

  cat >/etc/systemd/system/cloudflared-tunnel.service <<'EOF'
[Unit]
Description=Cloudflare Tunnel (browser-rendered SSH)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/local/bin/run-cloudflared-tunnel.sh
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

  systemctl daemon-reload
  systemctl enable --now cloudflared-tunnel.service
}

main() {
  log "Bootstrapping remote dev machine."
  install_base_packages
  install_github_cli
  install_node
  install_claude_cli
  install_cloudflared
  ensure_dev_user
  configure_sshd
  configure_tmux_login
  configure_git_identity
  configure_github_auth
  clone_or_update_repo
  configure_tmux_session
  configure_cloudflared_tunnel
  log "Bootstrap complete."
}

main "$@"
