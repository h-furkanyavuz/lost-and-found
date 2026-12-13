terraform {
  required_version = ">= 1.10.0"

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Remote state in the Azure state storage account created by scripts/bootstrap-azure.sh.
  # Values are passed with: terraform init -backend-config=../backend-azure.hcl -backend-config="key=entra.tfstate"
  backend "azurerm" {}
}

provider "azuread" {}
