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

  validation {
    condition     = can(regex("^ocid1\\.compartment\\.oc1\\..+$", var.compartment_id))
    error_message = "compartment_id must be a valid compartment OCID."
  }
}

variable "tenancy_ocid" {
  description = "OCI Tenancy OCID (required for IAM resources)"
  type        = string
  default     = ""

  validation {
    condition     = var.tenancy_ocid == "" || can(regex("^ocid1\\.tenancy\\.oc1\\..+$", var.tenancy_ocid))
    error_message = "tenancy_ocid must be empty or a valid tenancy OCID."
  }
}

# -----------------------------------------------------------------------------
# IAM Configuration
# -----------------------------------------------------------------------------
variable "enable_iam" {
  description = "Enable IAM resources (Dynamic Group, Policy)"
  type        = bool
  default     = true
}

variable "existing_dynamic_group_name" {
  description = "Name of an existing dynamic group to use instead of creating a new one (e.g., 'osmh-instances')"
  type        = string
  default     = ""

  validation {
    condition     = var.existing_dynamic_group_name == "" || can(regex("^[A-Za-z0-9._-]+$", var.existing_dynamic_group_name))
    error_message = "existing_dynamic_group_name must be empty or contain only letters, numbers, dots, underscores, and hyphens."
  }
}

variable "identity_domain_name" {
  description = "OCI identity domain name used in IAM policy subjects. Use 'Default' for the default identity domain."
  type        = string
  default     = "Default"

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9._-]*$", var.identity_domain_name))
    error_message = "identity_domain_name must be a valid OCI identity domain name."
  }
}

variable "osmh_admin_group_name" {
  description = "Name of the user group that administers OS Management Hub"
  type        = string
  default     = "Administrators"

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.osmh_admin_group_name))
    error_message = "osmh_admin_group_name must contain only letters, numbers, dots, underscores, and hyphens."
  }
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

  validation {
    condition     = can(regex("^[a-zA-Z0-9-]+$", var.environment))
    error_message = "environment must contain only letters, numbers, and hyphens."
  }
}

# -----------------------------------------------------------------------------
# Instance Discovery Configuration
# -----------------------------------------------------------------------------
variable "instance_ids" {
  description = "List of specific instance OCIDs to target. If empty, all running instances in the instance compartment are targeted."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for id in var.instance_ids : can(regex("^ocid1\\.instance\\.oc1\\..+$", id))])
    error_message = "Every entry in instance_ids must be a valid compute instance OCID."
  }
}

variable "instance_compartment_id" {
  description = "OCI Compartment OCID where the running instances live. If empty, uses the main compartment_id."
  type        = string
  default     = ""

  validation {
    condition     = var.instance_compartment_id == "" || can(regex("^ocid1\\.compartment\\.oc1\\..+$", var.instance_compartment_id))
    error_message = "instance_compartment_id must be empty or a valid compartment OCID."
  }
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
  description = "Set to true if Terraform is running on Windows (uses PowerShell), false if Linux/macOS (uses Bash)"
  type        = bool
  default     = false
}

# -----------------------------------------------------------------------------
# OS Family Configuration
# -----------------------------------------------------------------------------
variable "os_family" {
  description = "OS family version (ORACLE_LINUX_8, ORACLE_LINUX_9)"
  type        = string
  default     = "ORACLE_LINUX_9"

  validation {
    condition     = contains(["ORACLE_LINUX_8", "ORACLE_LINUX_9"], var.os_family)
    error_message = "os_family must be either ORACLE_LINUX_8 or ORACLE_LINUX_9."
  }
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

  validation {
    condition     = alltrue([for id in var.software_source_ids : can(regex("^ocid1\\.[a-z0-9-]+\\.oc1\\..+$", id))])
    error_message = "Every entry in software_source_ids must be a valid OCI resource OCID."
  }
}

variable "os_version_filter" {
  description = "Filter vendor software sources by Oracle Linux version (e.g., '8' or '9'). Empty = all versions"
  type        = string
  default     = ""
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
  description = "Day of week for WEEKLY schedule (MO, TU, WE, TH, FR, SA, SU); ignored for MONTHLY"
  type        = string
  default     = "SU"

  validation {
    condition     = contains(["MO", "TU", "WE", "TH", "FR", "SA", "SU"], var.schedule_day)
    error_message = "schedule_day must be one of MO, TU, WE, TH, FR, SA, SU."
  }
}

variable "schedule_month_day" {
  description = "Day of month (1-31) for MONTHLY schedule; ignored for WEEKLY"
  type        = number
  default     = 1

  validation {
    condition     = var.schedule_month_day >= 1 && var.schedule_month_day <= 31 && floor(var.schedule_month_day) == var.schedule_month_day
    error_message = "schedule_month_day must be an integer between 1 and 31."
  }
}

variable "time_next_execution" {
  description = "The desired time of the next execution in RFC 3339 format"
  type        = string

  validation {
    condition     = can(timeadd(var.time_next_execution, "0s"))
    error_message = "time_next_execution must be a valid RFC 3339 timestamp (for example 2030-01-01T02:00:00Z)."
  }
}

variable "reboot_timeout_in_mins" {
  description = "Timeout in minutes for reboot operations"
  type        = number
  default     = 30

  validation {
    condition     = var.reboot_timeout_in_mins > 0 && floor(var.reboot_timeout_in_mins) == var.reboot_timeout_in_mins
    error_message = "reboot_timeout_in_mins must be a positive whole number."
  }
}

variable "retry_intervals" {
  description = "List of retry intervals in minutes"
  type        = list(number)
  default     = [5, 10, 15]

  validation {
    condition     = length(var.retry_intervals) > 0 && alltrue([for i in var.retry_intervals : i > 0 && floor(i) == i])
    error_message = "retry_intervals must contain at least one positive whole number of minutes."
  }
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

  validation {
    condition     = var.notification_email == "" || can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.notification_email))
    error_message = "notification_email must be empty or a valid email address."
  }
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
