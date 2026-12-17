module "network" {
  source = "./modules/network"
  name   = "iac-${var.environment}"
}

module "compute" {
  source            = "./modules/compute"
  name              = "iac-${var.environment}"
  subnet_id         = module.network.subnet_id
  security_group_id = module.network.security_group_id
  public_key        = var.public_key
}
