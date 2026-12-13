variable "app_display_name" {
  description = "Display name of the Entra ID app registration."
  type        = string
  default     = "Lost & Found Campus"
}

variable "sign_in_audience" {
  description = "AzureADMyOrg = only accounts of your tenant (campus). AzureADMultipleOrgs = any work/school account."
  type        = string
  default     = "AzureADMyOrg"
}

variable "spa_redirect_uris" {
  description = "Redirect URIs of the single page app. Add the Static Web App URL after the first deployment."
  type        = list(string)
  default     = ["http://localhost:5173/"]
}
