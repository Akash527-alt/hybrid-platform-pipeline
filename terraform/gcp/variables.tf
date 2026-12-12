variable "project_id" {
  type    = string
  default = "my-gcp-project"
}

variable "region" {
  type    = string
  default = "asia-south1"
}

variable "zone" {
  type    = string
  default = "asia-south1-a"
}

variable "container_image" {
  type    = string
  default = "nginxdemos/hello"
}

variable "container_port" {
  type    = number
  default = 80
}

variable "public_port" {
  type    = number
  default = 8081
}

variable "firewall_rules" {
  type = list(object({
    protocol    = string
    port        = number
    source_cidr = string
  }))
  default = [{ protocol = "tcp", port = 8081, source_cidr = "0.0.0.0/0" }]
}
