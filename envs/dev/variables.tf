# =============================================================================
# DEV Environment Variables
# =============================================================================

variable "region" {
  description = "OCI Region"
  type        = string
  default     = "us-ashburn-1"
}

variable "tenancy_ocid" {
  description = "OCI Tenancy OCID"
  type        = string
  default     = ""
}

variable "compartment_id" {
  description = "OCI Compartment OCID"
  type        = string
}

variable "time_next_execution" {
  description = "The desired time of the next execution in RFC 3339 format"
  type        = string
}

variable "notification_email" {
  description = "Email address for OSMH notifications"
  type        = string
  default     = ""
}

variable "software_source_ids" {
  description = "List of SELECTED software source OCIDs"
  type        = list(string)
  default     = []
}

variable "environment" {
  description = "Environment name (dev, stg, prd)"
  type        = string
  default     = "dev"
}

variable "instance_tag_key" {
  description = "Tag key for instance discovery"
  type        = string
  default     = "environment"
}

variable "instance_tag_value" {
  description = "Tag value for instance discovery"
  type        = string
  default     = "dev"
}

variable "enable_iam" {
  description = "Enable IAM resources (Dynamic Group, Policy)"
  type        = bool
  default     = false
}

variable "arch_type" {
  description = "CPU architecture type (X86_64 or AARCH64)"
  type        = string
  default     = "X86_64"
}
