terraform {
  required_version = ">= 1.10.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.50"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
  }

  # Remote state: Azure Storage account created by scripts/bootstrap-azure.sh.
  # terraform init -backend-config=../backend-azure.hcl -backend-config="key=azure.tfstate"
  backend "azurerm" {}
}

# Authentication comes from environment variables:
#   locally : az login  (+ ARM_SUBSCRIPTION_ID)
#   CI      : ARM_CLIENT_ID / ARM_TENANT_ID / ARM_SUBSCRIPTION_ID / ARM_USE_OIDC=true (GitHub OIDC)
provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy          = true
      recover_soft_deleted_key_vaults       = true
      purge_soft_deleted_secrets_on_destroy = true
      recover_soft_deleted_secrets          = true
    }
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}
