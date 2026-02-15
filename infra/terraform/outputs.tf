output "instance_name" {
  value       = google_compute_instance.vm.name
  description = "Name of the VM instance."
}

output "zone" {
  value       = local.zone
  description = "Zone where VM is deployed."
}

output "external_ip" {
  value       = google_compute_address.vm.address
  description = "Static external IP of the VM."
}

output "gcloud_ssh_command" {
  value       = "gcloud compute ssh ${var.dev_user}@${google_compute_instance.vm.name} --project ${var.project_id} --zone ${local.zone}"
  description = "SSH command to connect using gcloud as the configured dev user."
}

output "browser_ssh_url" {
  value       = var.cloudflare_browser_ssh_url
  description = "Cloudflare browser-rendered SSH URL when enabled."
}

output "cloudflare_browser_ssh_enabled" {
  value       = var.enable_cloudflare_browser_ssh
  description = "Whether Cloudflare tunnel service is enabled on VM."
}

output "workspace_dir" {
  value       = var.workspace_dir
  description = "Workspace directory on VM."
}
