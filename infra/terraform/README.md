# Terraform: Claude Remote Dev Box (V0)

This Terraform stack provisions a single Google Compute Engine VM with:
1. A static external IP.
2. SSH firewall rules.
3. Startup bootstrap that installs Claude Code CLI, `gh`, `tmux`, and `openssh-server`.
4. Optional GitHub auth using a Secret Manager token.
5. Optional repo clone/checkout at boot.
6. Optional Cloudflare tunnel service for browser-rendered SSH access.

## Prerequisites
1. Terraform `>= 0.14.7` (`1.x` recommended)
2. Google Cloud SDK (`gcloud`) authenticated to your project.
3. Billing-enabled GCP project.
4. Enabled APIs:
   - `compute.googleapis.com`
   - `secretmanager.googleapis.com` (if using GitHub token and/or Cloudflare token secrets)
5. Your public IP CIDR for ingress allowlists (typically `x.x.x.x/32`).

## Quick Start
1. Copy and edit variables:
   ```bash
   cp terraform.tfvars.example terraform.tfvars
   ```
2. Initialize and apply:
   ```bash
   terraform init
   terraform apply
   ```
3. Get outputs:
   ```bash
   terraform output external_ip
   terraform output gcloud_ssh_command
   terraform output browser_ssh_url
   ```
4. Connect to VM over SSH:
   ```bash
   $(terraform output -raw gcloud_ssh_command)
   ```

## Optional: GitHub Token Secret
1. Create secret:
   ```bash
   echo -n "ghp_or_github_token_here" | gcloud secrets create github-token --data-file=-
   ```
2. Set in `terraform.tfvars`:
   ```hcl
   github_token_secret_resource = "projects/<project-id>/secrets/github-token/versions/latest"
   ```
3. Re-apply Terraform. Startup script will run `gh auth login` for the dev user.

## Optional: Browser SSH via Cloudflare
This keeps terminal semantics real by routing a normal SSH service through Cloudflare.

1. Create Cloudflare tunnel token secret:
   ```bash
   echo -n "<cloudflare-tunnel-token>" | gcloud secrets create cloudflare-tunnel-token --data-file=-
   ```
2. Set variables in `terraform.tfvars`:
   ```hcl
   enable_cloudflare_browser_ssh          = true
   cloudflare_tunnel_token_secret_resource = "projects/<project-id>/secrets/cloudflare-tunnel-token/versions/latest"
   cloudflare_browser_ssh_url             = "https://ssh.example.com"
   ```
3. In Cloudflare Zero Trust, configure:
   - A self-hosted SSH application for your hostname.
   - Browser rendering enabled for SSH.
   - Access policies for your identity provider.
4. Re-apply Terraform and verify on VM:
   ```bash
   sudo systemctl status cloudflared-tunnel
   ```

## Day 2 Operations
1. Reboot VM:
   ```bash
   gcloud compute instances reset <instance-name> --zone <zone>
   ```
2. Watch startup logs:
   ```bash
   gcloud compute instances get-serial-port-output <instance-name> --zone <zone> --port 1
   ```
3. SSH in:
   ```bash
   $(terraform output -raw gcloud_ssh_command)
   ```
4. Check SSH service status:
   ```bash
   sudo systemctl status ssh
   ```
5. If browser SSH is enabled, check Cloudflare tunnel status:
   ```bash
   sudo systemctl status cloudflared-tunnel
   ```

## Security Notes
1. Keep `ssh_allowed_cidrs` tight.
2. Prefer browser SSH through Cloudflare Access over opening SSH to `0.0.0.0/0`.
3. Rotate GitHub and Cloudflare tokens regularly.

## Destroy
```bash
terraform destroy
```
