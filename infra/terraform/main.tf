data "google_compute_zones" "available" {
  region = var.region
  status = "UP"
}

data "google_project" "current" {
  project_id = var.project_id
}

locals {
  zone            = var.zone != null ? var.zone : data.google_compute_zones.available.names[0]
  network_name    = "${var.name}-network"
  subnetwork_name = "${var.name}-subnet"
  instance_tag    = "${var.name}-node"

  github_secret_parent            = var.github_token_secret_resource == "" ? "" : split("/versions/", var.github_token_secret_resource)[0]
  cloudflare_secret_parent        = var.cloudflare_tunnel_token_secret_resource == "" ? "" : split("/versions/", var.cloudflare_tunnel_token_secret_resource)[0]
  default_compute_service_account = "${data.google_project.current.number}-compute@developer.gserviceaccount.com"
  vm_service_account              = var.create_service_account ? google_service_account.vm[0].email : (var.service_account_email != "" ? var.service_account_email : local.default_compute_service_account)
}

resource "google_service_account" "vm" {
  count        = var.create_service_account ? 1 : 0
  account_id   = substr(replace("${var.name}-sa", "_", "-"), 0, 30)
  display_name = "${var.name} VM service account"
}

resource "google_secret_manager_secret_iam_member" "github_secret_access" {
  count     = var.github_token_secret_resource == "" ? 0 : 1
  secret_id = local.github_secret_parent
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${local.vm_service_account}"
}

resource "google_secret_manager_secret_iam_member" "cloudflare_secret_access" {
  count     = var.enable_cloudflare_browser_ssh && var.cloudflare_tunnel_token_secret_resource != "" ? 1 : 0
  secret_id = local.cloudflare_secret_parent
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${local.vm_service_account}"
}

resource "google_compute_network" "main" {
  name                    = local.network_name
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "main" {
  name                     = local.subnetwork_name
  ip_cidr_range            = "10.20.0.0/24"
  region                   = var.region
  network                  = google_compute_network.main.id
  private_ip_google_access = true
}

resource "google_compute_firewall" "ssh" {
  count   = length(var.ssh_allowed_cidrs) > 0 ? 1 : 0
  name    = "${var.name}-allow-ssh"
  network = google_compute_network.main.name

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = var.ssh_allowed_cidrs
  target_tags   = [local.instance_tag]
}

resource "google_compute_address" "vm" {
  name   = "${var.name}-ip"
  region = var.region
}

resource "google_compute_instance" "vm" {
  name         = var.name
  machine_type = var.machine_type
  zone         = local.zone
  tags         = concat(var.instance_tags, [local.instance_tag])
  labels       = var.labels

  boot_disk {
    initialize_params {
      image = "projects/ubuntu-os-cloud/global/images/family/ubuntu-2204-lts"
      size  = var.boot_disk_size_gb
      type  = var.boot_disk_type
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.main.id
    access_config {
      nat_ip = google_compute_address.vm.address
    }
  }

  service_account {
    email  = local.vm_service_account
    scopes = ["cloud-platform"]
  }

  metadata_startup_script = templatefile("${path.module}/scripts/startup.sh.tpl", {
    dev_user                                = var.dev_user
    workspace_dir                           = var.workspace_dir
    repo_url                                = var.repo_url
    repo_ref                                = var.repo_ref
    claude_npm_package                      = var.claude_npm_package
    github_token_secret_resource            = var.github_token_secret_resource
    enable_cloudflare_browser_ssh           = var.enable_cloudflare_browser_ssh
    cloudflare_tunnel_token_secret_resource = var.cloudflare_tunnel_token_secret_resource
    git_user_name                           = var.git_user_name
    git_user_email                          = var.git_user_email
  })

  metadata = {
    enable-oslogin = "FALSE"
  }

  depends_on = [
    google_secret_manager_secret_iam_member.github_secret_access,
    google_secret_manager_secret_iam_member.cloudflare_secret_access,
  ]
}
