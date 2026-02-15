variable "project_id" {
  description = "Google Cloud project ID."
  type        = string
}

variable "region" {
  description = "GCP region for network and VM."
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "GCP zone for VM. If null, first available zone in region is used."
  type        = string
  default     = null
}

variable "name" {
  description = "Base name for created resources."
  type        = string
  default     = "claude-remote-dev"
}

variable "machine_type" {
  description = "Compute Engine machine type."
  type        = string
  default     = "e2-standard-2"
}

variable "boot_disk_size_gb" {
  description = "Boot disk size in GB."
  type        = number
  default     = 60
}

variable "boot_disk_type" {
  description = "Boot disk type."
  type        = string
  default     = "pd-balanced"
}

variable "ssh_allowed_cidrs" {
  description = "Allowed CIDR blocks for SSH (port 22). Empty list disables direct SSH ingress."
  type        = list(string)
  default     = []
}

variable "dev_user" {
  description = "Linux user that owns workspace and terminal sessions."
  type        = string
  default     = "dev"
}

variable "workspace_dir" {
  description = "Workspace root on VM."
  type        = string
  default     = "/workspace"
}

variable "repo_url" {
  description = "Repository URL to clone at boot. Leave empty to skip clone."
  type        = string
  default     = ""
}

variable "repo_ref" {
  description = "Branch or ref to checkout after clone/fetch."
  type        = string
  default     = "main"
}

variable "claude_npm_package" {
  description = "NPM package to install for Claude Code CLI."
  type        = string
  default     = "@anthropic-ai/claude-code"
}

variable "github_token_secret_resource" {
  description = "Secret Manager version resource for GitHub token, e.g. projects/<id>/secrets/<name>/versions/latest. Empty disables auto-login."
  type        = string
  default     = ""
}

variable "enable_cloudflare_browser_ssh" {
  description = "Enable Cloudflare Tunnel service for browser-rendered SSH access."
  type        = bool
  default     = false
}

variable "cloudflare_tunnel_token_secret_resource" {
  description = "Secret Manager version resource containing Cloudflare tunnel token. Required when enable_cloudflare_browser_ssh is true."
  type        = string
  default     = ""
}

variable "cloudflare_browser_ssh_url" {
  description = "Cloudflare Access browser SSH URL for operators (optional output), e.g. https://ssh.example.com."
  type        = string
  default     = ""
}

variable "git_user_name" {
  description = "Global git user.name to set for dev user. Empty leaves unset."
  type        = string
  default     = ""
}

variable "git_user_email" {
  description = "Global git user.email to set for dev user. Empty leaves unset."
  type        = string
  default     = ""
}

variable "create_service_account" {
  description = "Create dedicated service account for VM."
  type        = bool
  default     = true
}

variable "service_account_email" {
  description = "Existing service account email to use when create_service_account is false."
  type        = string
  default     = ""
}

variable "instance_tags" {
  description = "Additional network tags for VM."
  type        = list(string)
  default     = []
}

variable "labels" {
  description = "Labels to apply to VM resources."
  type        = map(string)
  default     = {}
}
