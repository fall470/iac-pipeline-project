terraform {
  backend "s3" {
    bucket       = "iac-pipeline-tfstate-747482682571"
    key          = "infra/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}