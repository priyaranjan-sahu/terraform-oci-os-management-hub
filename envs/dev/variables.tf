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

variable "software_source_ids_ol8" {
  description = "List of SELECTED software source OCIDs for Oracle Linux 8"
  type        = list(string)
  default     = []
}

variable "software_source_ids_ol9" {
  description = "List of SELECTED software source OCIDs for Oracle Linux 9"
  type        = list(string)
  default     = []
}

variable "environment" {
  description = "Environment name (dev, stg, prd)"
  type        = string
  default     = "dev"
}

variable "instance_compartment_id" {
  description = "Compartment for the instances (if different from management compartment)"
  type        = string
  default     = ""
}

variable "instance_ids" {
  description = "Specific instance IDs to register (bypasses compartment blanket grab)"
  type        = list(string)
  default     = []
}

variable "enable_iam" {
  description = "Enable IAM resources (Dynamic Group, Policy)"
  type        = bool
  default     = true
}

variable "arch_type" {
  description = "CPU architecture type (X86_64 or AARCH64)"
  type        = string
  default     = "X86_64"
}

variable "enable_auto_registration" {
  description = "Enable automatic execution of OSMH registration script via local-exec during apply"
  type        = bool
  default     = false
}

variable "is_windows_runner" {
  description = "Set to true if Terraform is running on Windows (uses PowerShell), false if Linux (uses Bash)"
  type        = bool
  default     = true
}

variable "os_family" {
  description = "OS family version (Deprecated in favor of dual module support)"
  type        = string
  default     = "ORACLE_LINUX_8"
}

variable "existing_dynamic_group_name" {
  description = "Name of existing dynamic group to use (e.g., 'osmh-instances')"
  type        = string
  default     = ""
}
