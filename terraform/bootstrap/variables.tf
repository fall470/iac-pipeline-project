variable "github_repo" {
  description = "Depot GitHub autorise (format user/repo)"
  type        = string
  default     = "fall470/iac-pipeline-project"
}

variable "state_bucket_name" {
  description = "Nom du bucket S3 pour le state (doit etre unique mondialement)"
  type        = string
  default     = "iac-pipeline-tfstate-747482682571"
}