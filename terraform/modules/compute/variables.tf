variable "name" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "security_group_id" {
  type = string
}

variable "public_key" {
  description = "Cle publique SSH"
  type        = string
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}