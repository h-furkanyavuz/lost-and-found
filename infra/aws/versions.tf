terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.50"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.6"
    }
  }

  # Remote state: S3 bucket created by scripts/bootstrap-aws.sh (native S3 locking, no DynamoDB).
  # terraform init -backend-config=../backend-aws.hcl
  backend "s3" {}
}

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = {
      project    = "lost-and-found"
      managed_by = "terraform"
    }
  }
}

# Used to (1) read the Cosmos DB endpoint/key and the Static Web App hostname and
# (2) write the S3 credentials of the API into Azure Key Vault.
provider "azurerm" {
  features {}
}
