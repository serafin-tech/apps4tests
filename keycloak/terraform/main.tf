terraform {
  required_version = ">= 1.0"
  required_providers {
    keycloak = {
      source  = "keycloak/keycloak"
      version = "~> 4.0"
    }
  }
  backend "local" {
    path = "terraform.tfstate"
  }
}

provider "keycloak" {
  client_id = var.keycloak_client_id
  url       = var.keycloak_url
  realm     = "master"
  username  = var.keycloak_username
  password  = var.keycloak_password
}

# Local variables for realm configuration
locals {
  realm_name = "myorg"
  realm_id   = "1e9b1f5f-82f7-4e9a-9681-c3da7d823334"
}
