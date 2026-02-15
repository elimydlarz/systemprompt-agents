# Deployment Plan

## 1. Target Configuration
Set `/Users/elimydlarz/projects/claude-code-cli-web/infra/terraform/terraform.tfvars` to:
- `region = "asia-southeast3"` (Bangkok)
- `machine_type = "n4-highcpu-2"` (24/7 lower-cost on-demand)
- `boot_disk_size_gb = 30`
- `ssh_allowed_cidrs = ["0.0.0.0/0"]` temporarily (tighten after first login)

## 2. Authentication and Project
1. Refresh GCP auth with `gcloud auth login --no-launch-browser`.
2. Confirm active project is `gen-lang-client-0190192181`.

## 3. Required APIs
Enable:
- `compute.googleapis.com`
- `secretmanager.googleapis.com`
- `iam.googleapis.com` (if needed by service account roles)

## 4. Terraform Apply
Run in `/Users/elimydlarz/projects/claude-code-cli-web/infra/terraform`:
1. `terraform init`
2. `terraform validate`
3. `terraform apply -auto-approve`

## 5. Capture Outputs
Collect:
- VM external IP
- SSH command (`gcloud_ssh_command`)
- Browser SSH URL output (if Cloudflare enabled)

## 6. First Access Verification
1. SSH in as `dev` user.
2. Verify `claude --version`, `gh --version`, and `tmux` auto-attach behavior.
3. Verify workspace path and optional repo checkout.

## 7. Optional Browser SSH (Cloudflare)
1. Create tunnel token secret in Secret Manager.
2. Set Cloudflare variables in `terraform.tfvars`.
3. Re-apply Terraform.
4. Confirm `cloudflared-tunnel` service health.

## 8. Security Hardening
1. Replace `0.0.0.0/0` with fixed IP `/32`.
2. Keep SSH key-only auth and root login disabled.
3. Rotate GitHub/Cloudflare secrets if used.

## 9. Cost Guardrails
1. Keep `n4-highcpu-2` and 30GB disk.
2. Avoid unnecessary static/public IPv4 charges where possible.
3. Re-check billing after 24-48 hours of runtime.

## 10. Done Checklist
1. Persistent terminal confirmed.
2. Claude CLI usable.
3. GitHub push path working.
4. Browser SSH working (if enabled).
5. Final locked-down firewall in place.
