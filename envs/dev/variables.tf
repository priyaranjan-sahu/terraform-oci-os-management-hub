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

  validation {
    condition     = var.tenancy_ocid == "" || can(regex("^ocid1\\.tenancy\\.oc1\\..+$", var.tenancy_ocid))
    error_message = "tenancy_ocid must be empty or a valid tenancy OCID."
  }
}

variable "compartment_id" {
  description = "OCI Compartment OCID"
  type        = string

  validation {
    condition     = can(regex("^ocid1\\.compartment\\.oc1\\..+$", var.compartment_id))
    error_message = "compartment_id must be a valid compartment OCID."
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

variable "notification_email" {
  description = "Email address for OSMH notifications"
  type        = string
  default     = ""

  validation {
    condition     = var.notification_email == "" || can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.notification_email))
    error_message = "notification_email must be empty or a valid email address."
  }
}

variable "software_source_ids_ol8" {
  description = "List of SELECTED software source OCIDs for Oracle Linux 8"
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for id in var.software_source_ids_ol8 : can(regex("^ocid1\\.[a-z0-9-]+\\.oc1\\..+$", id))])
    error_message = "Every entry in software_source_ids_ol8 must be a valid OCI resource OCID."
  }
}

variable "software_source_ids_ol9" {
  description = "List of SELECTED software source OCIDs for Oracle Linux 9"
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for id in var.software_source_ids_ol9 : can(regex("^ocid1\\.[a-z0-9-]+\\.oc1\\..+$", id))])
    error_message = "Every entry in software_source_ids_ol9 must be a valid OCI resource OCID."
  }
}

variable "environment" {
  description = "Environment name (dev, stg, prd)"
  type        = string
  default     = "dev"

  validation {
    condition     = can(regex("^[a-zA-Z0-9-]+$", var.environment))
    error_message = "environment must contain only letters, numbers, and hyphens."
  }
}

variable "instance_compartment_id" {
  description = "Compartment for the instances (if different from management compartment)"
  type        = string
  default     = ""

  validation {
    condition     = var.instance_compartment_id == "" || can(regex("^ocid1\\.compartment\\.oc1\\..+$", var.instance_compartment_id))
    error_message = "instance_compartment_id must be empty or a valid compartment OCID."
  }
}

variable "instance_ids" {
  description = "Specific instance IDs to register (bypasses compartment blanket grab)"
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for id in var.instance_ids : can(regex("^ocid1\\.instance\\.oc1\\..+$", id))])
    error_message = "Every entry in instance_ids must be a valid compute instance OCID."
  }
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

  validation {
    condition     = contains(["X86_64", "AARCH64"], var.arch_type)
    error_message = "arch_type must be either X86_64 or AARCH64."
  }
}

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

variable "existing_dynamic_group_name" {
  description = "Name of existing dynamic group to use (e.g., 'osmh-instances')"
  type        = string
  default     = ""

  validation {
    condition     = var.existing_dynamic_group_name == "" || can(regex("^[A-Za-z0-9._-]+$", var.existing_dynamic_group_name))
    error_message = "existing_dynamic_group_name must be empty or contain only letters, numbers, dots, underscores, and hyphens."
  }
}

variable "identity_domain_name" {
  description = "OCI identity domain name used in IAM policy subjects"
  type        = string
  default     = "Default"

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9._-]*$", var.identity_domain_name))
    error_message = "identity_domain_name must be a valid OCI identity domain name."
  }
}

variable "osmh_admin_group_name" {
  description = "Name of the OCI IAM group that administers OS Management Hub"
  type        = string
  default     = "Administrators"

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.osmh_admin_group_name))
    error_message = "osmh_admin_group_name must contain only letters, numbers, dots, underscores, and hyphens."
  }
}
