variable "name_suffix" {
  description = "Short unique lowercase suffix (3-8 letters/digits) used in globally unique names, e.g. fy7k2."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9]{3,8}$", var.name_suffix))
    error_message = "The name_suffix must be 3-8 lowercase letters or digits."
  }
}

variable "location" {
  description = "Azure region for most resources."
  type        = string
  default     = "northeurope"
}

variable "cosmos_location" {
  description = "Region of Cosmos DB (separate from location: North/West Europe are capacity-restricted for this subscription)."
  type        = string
  default     = "swedencentral"
}

variable "swa_location" {
  description = "Static Web Apps is only offered in a few regions (westeurope, eastus2, centralus, westus2, eastasia)."
  type        = string
  default     = "eastus2"
}

variable "cosmos_free_tier" {
  description = "Use the Cosmos DB free tier (only one per subscription). If false, the serverless capacity mode is used."
  type        = bool
  default     = true
}

variable "entra_client_id" {
  description = "Client ID of the Entra ID app registration (output of infra/entra)."
  type        = string
}

variable "entra_tenant_id" {
  description = "Tenant ID of the Entra ID app registration."
  type        = string
}

variable "aws_region" {
  description = "AWS region of the media bucket."
  type        = string
  default     = "eu-north-1"
}

variable "extra_cors_origins" {
  description = "Extra origins allowed to call the API (local development)."
  type        = list(string)
  default     = ["http://localhost:5173"]
}
