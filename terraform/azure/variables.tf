variable "location" {
  type    = string
  default = "southeastasia" # change if your student subscription restricts regions
}

variable "prefix" {
  type    = string
  default = "hybrid"
}

variable "vm_size" {
  type    = string
  default = "Standard_B1s" # smallest, cheapest size
}

variable "admin_username" {
  type    = string
  default = "azureuser"
}

variable "container_image" {
  type        = string
  default     = "nginxdemos/hello" # replace with the image you pushed to a registry
  description = "Container image the VM runs"
}

variable "container_port" {
  type    = number
  default = 80
}

variable "public_port" {
  type        = number
  default     = 8081
  description = "Port exposed on the VM. Must be allowed by firewall_rules."
}

variable "firewall_rules" {
  type = list(object({
    protocol    = string
    port        = number
    source_cidr = string
  }))
  default = [{ protocol = "tcp", port = 8081, source_cidr = "0.0.0.0/0" }]
}
