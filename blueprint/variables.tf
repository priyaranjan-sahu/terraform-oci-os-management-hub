# =============================================================================
# OCI OS Management Hub - Variables
# =============================================================================

# -----------------------------------------------------------------------------
# OCI Provider Variables (for environment module)
# -----------------------------------------------------------------------------
variable "region" {
  description = "OCI Region"
  type        = string
  default     = "us-ashburn-1"
}

variable "compartment_id" {
  description = "OCI Compartment OCID"
  type        = string
}

variable "tenancy_ocid" {
  description = "OCI Tenancy OCID (required for IAM resources)"
  type        = string
  default     = ""
}

# -----------------------------------------------------------------------------
# IAM Configuration
# -----------------------------------------------------------------------------
variable "enable_iam" {
  description = "Enable IAM resources (Dynamic Group, Policy)"
  type        = bool
  default     = true
}

variable "existing_dynamic_group_id" {
  description = "OCID of an existing dynamic group to use instead of creating a new one"
  type        = string
  default     = ""
}

variable "existing_policy_id" {
  description = "OCID of an existing IAM policy to use instead of creating a new one"
  type        = string
  default     = ""
}

variable "existing_dynamic_group_name" {
  description = "Name of an existing dynamic group to use instead of creating a new one (e.g., 'osmh-instances')"
  type        = string
  default     = ""
}

variable "osmh_admin_group_name" {
  description = "Name of the user group that administers OS Management Hub"
  type        = string
  default     = "Administrators"
}

variable "is_default_profile" {
  description = "Set the registration profile as the default for matching instances"
  type        = bool
  default     = false
}

# -----------------------------------------------------------------------------
# Environment Configuration
# -----------------------------------------------------------------------------
variable "environment" {
  description = "Environment name (dev, stg, prd)"
  type        = string
  default     = "dev"
}

# -----------------------------------------------------------------------------
# Instance Discovery Configuration
# -----------------------------------------------------------------------------
variable "instance_ids" {
  description = "List of specific instance OCIDs to target. If empty, all instances in the compartment are targeted."
  type        = list(string)
  default     = []
}

variable "instance_compartment_id" {
  description = "OCI Compartment OCID where the running instances live. If empty, uses the main compartment_id."
  type        = string
  default     = ""
}

# -----------------------------------------------------------------------------
# Auto Registration Configuration
# -----------------------------------------------------------------------------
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

# -----------------------------------------------------------------------------
# OS Family Configuration
# -----------------------------------------------------------------------------
variable "os_family" {
  description = "OS family version (ORACLE_LINUX_8, ORACLE_LINUX_9)"
  type        = string
  default     = "ORACLE_LINUX_9"
}

# -----------------------------------------------------------------------------
# Managed Instance Group Configuration
# -----------------------------------------------------------------------------
variable "arch_type" {
  description = "CPU architecture type (X86_64 or AARCH64)"
  type        = string
  default     = "X86_64"
  validation {
    condition     = contains(["X86_64", "AARCH64"], var.arch_type)
    error_message = "arch_type must be either X86_64 or AARCH64."
  }
}

variable "software_source_ids" {
  description = "List of software source OCIDs. If empty, vendor sources are auto-discovered"
  type        = list(string)
  default     = []
}

variable "os_version_filter" {
  description = "Filter vendor software sources by Oracle Linux version (e.g., '8' or '9'). Empty = all versions"
  type        = string
  default     = ""
}

variable "os_family_versions" {
  description = "List of Oracle Linux versions to target (e.g., ['ORACLE_LINUX_8', 'ORACLE_LINUX_9'])"
  type        = list(string)
  default     = ["ORACLE_LINUX_8", "ORACLE_LINUX_9"]
}

# -----------------------------------------------------------------------------
# Scheduled Job Configuration
# -----------------------------------------------------------------------------
variable "enable_scheduled_job" {
  description = "Enable or disable the scheduled patching job"
  type        = bool
  default     = true
}

variable "update_type" {
  description = "Update type: ALL or SECURITY"
  type        = string
  default     = "ALL"
  validation {
    condition     = contains(["ALL", "SECURITY"], var.update_type)
    error_message = "update_type must be either ALL or SECURITY."
  }
}

variable "frequency" {
  description = "Scheduling frequency: WEEKLY or MONTHLY"
  type        = string
  default     = "WEEKLY"
  validation {
    condition     = contains(["WEEKLY", "MONTHLY"], var.frequency)
    error_message = "frequency must be either WEEKLY or MONTHLY."
  }
}

variable "schedule_day" {
  description = "Day of week for WEEKLY schedule (MO, TU, WE, TH, FR, SA, SU)"
  type        = string
  default     = "SU"
}

variable "time_next_execution" {
  description = "The desired time of the next execution in RFC 3339 format"
  type        = string
}

variable "reboot_timeout_in_mins" {
  description = "Timeout in minutes for reboot operations"
  type        = number
  default     = 30
}

variable "retry_intervals" {
  description = "List of retry intervals in minutes"
  type        = list(number)
  default     = [5, 10, 15]
}

# -----------------------------------------------------------------------------
# Notification Configuration
# -----------------------------------------------------------------------------
variable "enable_notifications" {
  description = "Enable or disable ONS notifications"
  type        = bool
  default     = true
}

variable "notification_email" {
  description = "Email address for notifications"
  type        = string
  default     = ""
}

# -----------------------------------------------------------------------------
# Tags
# -----------------------------------------------------------------------------
variable "freeform_tags" {
  description = "Freeform tags for resources"
  type        = map(string)
  default     = {}
}

variable "resource_suffix" {
  description = "Optional suffix for resource names to avoid collisions (e.g., '-OL8', '-OL9')"
  type        = string
  default     = ""
}
