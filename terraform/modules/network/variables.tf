variable "name" {
  type = string
}

variable "app_port" {
  type    = number
  default = 8080
}

variable "ssh_cidr" {
  description = "CIDR autorise pour SSH"
  type        = string
  default     = "0.0.0.0/0"
}