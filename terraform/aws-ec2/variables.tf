variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "instance_type" {
  type    = string
  default = "t3.micro" # Free Tier eligible in most regions
}

variable "ami_id" {
  type        = string
  default     = null
  description = "Optional. If null, the latest Ubuntu 22.04 AMI is looked up."
}

variable "use_localstack" {
  type        = bool
  default     = false
  description = "Point the provider at LocalStack (http://localhost:4566) instead of real AWS"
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

variable "localstack_endpoint" {
  type        = string
  default     = "http://localhost:4566"
  description = "LocalStack address. From inside the Jenkins container use http://host.docker.internal:4566"
}
