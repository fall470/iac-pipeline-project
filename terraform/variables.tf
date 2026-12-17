variable "environment" {
  description = "Environnement (dev ou staging)"
  type        = string
  default     = "dev"
}

variable "public_key" {
  description = "Cle publique SSH"
  type        = string
}