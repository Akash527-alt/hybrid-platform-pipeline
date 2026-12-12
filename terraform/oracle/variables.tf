variable "region" {
  type    = string
  default = "ap-mumbai-1"
}

variable "firewall_rules" {
  type = list(object({
    protocol    = string
    port        = number
    source_cidr = string
  }))
  default = [{ protocol = "tcp", port = 8081, source_cidr = "0.0.0.0/0" }]
}
