variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "use_localstack" {
  type    = bool
  default = false
}

variable "localstack_endpoint" {
  type        = string
  default     = "http://localhost:4566"
  description = "LocalStack address. From inside the Jenkins container use http://host.docker.internal:4566"
}
