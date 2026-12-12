terraform {
  required_version = ">= 1.5"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

resource "google_compute_firewall" "app" {
  name          = "hybrid-app-fw"
  network       = "default"
  direction     = "INGRESS"
  source_ranges = distinct([for r in var.firewall_rules : r.source_cidr])
  target_tags   = ["hybrid-app"]

  dynamic "allow" {
    for_each = var.firewall_rules
    content {
      protocol = allow.value.protocol
      ports    = [tostring(allow.value.port)]
    }
  }
}

resource "google_compute_instance" "app" {
  name         = "hybrid-app"
  machine_type = "e2-micro"
  tags         = ["hybrid-app"]

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2204-lts"
    }
  }

  network_interface {
    network = "default"
    access_config {} # gives the VM a public IP
  }

  metadata_startup_script = templatefile("${path.module}/startup.sh.tpl", {
    image          = var.container_image
    container_port = var.container_port
    public_port    = var.public_port
  })
}
