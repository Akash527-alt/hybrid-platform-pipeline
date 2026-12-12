# DESIGN STUB: shows how the platform's firewall rules map to Oracle Cloud (OCI).
# A full module would add: VCN, subnet, internet gateway, oci_core_security_list
# (using local.ingress_rules) and an oci_core_instance that runs the container.
terraform {
  required_version = ">= 1.5"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 6.0"
    }
  }
}

provider "oci" {
  region = var.region
}

locals {
  # OCI protocol numbers: 6 = TCP, 17 = UDP
  ingress_rules = [
    for r in var.firewall_rules : {
      protocol = r.protocol == "tcp" ? "6" : "17"
      source   = r.source_cidr
      port     = r.port
    }
  ]
}

output "planned_ingress_rules" {
  value = local.ingress_rules
}
