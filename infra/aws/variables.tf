variable "name_suffix" {
  description = "Same suffix as in infra/azure."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9]{3,8}$", var.name_suffix))
    error_message = "The name_suffix must be 3-8 lowercase letters or digits."
  }
}

variable "aws_region" {
  description = "AWS region."
  type        = string
  default     = "eu-north-1"
}

variable "extra_cors_origins" {
  description = "Extra origins allowed to upload/download from the bucket (local development)."
  type        = list(string)
  default     = ["http://localhost:5173"]
}

variable "thumbnail_lambda_dir" {
  description = "Folder with the thumbnail Lambda code (node_modules must be installed)."
  type        = string
  default     = "../../lambdas/thumbnail"
}
