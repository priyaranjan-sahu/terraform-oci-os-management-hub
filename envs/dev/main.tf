# =============================================================================
# DEV Environment - OSMH Configuration
# =============================================================================

# OCI Provider Configuration
# Uses ~/.oci/config file or environment variables
terraform {
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 8.0"
    }
  }
}

provider "oci" {
  region = var.region
}

module "osmh_dev" {
  source = "../../blueprint"

  # Environment Configuration
  environment    = "dev"
  compartment_id = var.compartment_id
  tenancy_ocid   = var.tenancy_ocid

  # Instance Discovery (using tags)
  instance_tag_key   = "environment"
  instance_tag_value = "dev"

  # IAM Configuration
  enable_iam            = true
  osmh_admin_group_name = "Administrators"
  is_default_profile    = false

  # Notification Configuration
  enable_notifications = true
  notification_email   = var.notification_email

  # Scheduled Job Configuration
  enable_scheduled_job   = true
  update_type            = "ALL"
  frequency              = "WEEKLY"
  schedule_day           = "MO"
  time_next_execution    = var.time_next_execution
  reboot_timeout_in_mins = 30
  retry_intervals        = [5, 10, 15]

  # Architecture
  arch_type = "X86_64"

  # Software Sources (auto-discovered from Oracle vendor sources)
  # Leave empty to auto-discover, or provide specific OCIDs
  software_source_ids = var.software_source_ids
  os_version_filter   = ""
  os_family_versions  = ["ORACLE_LINUX_8", "ORACLE_LINUX_9"]

  # Tags
  freeform_tags = {
    project     = "os-management-hub"
    environment = "dev"
    managed_by  = "terraform"
  }
}

# -----------------------------------------------------------------------------
# Variables for DEV environment
# -----------------------------------------------------------------------------

variable "region" {
  description = "OCI Region"
  type        = string
  default     = "us-ashburn-1"
}

variable "time_next_execution" {
  description = "The desired time of the next execution in RFC 3339 format"
  type        = string
}

variable "compartment_id" {
  description = "OCI Compartment OCID"
  type        = string
  # Update this with your actual compartment OCID
}

variable "tenancy_ocid" {
  description = "OCI Tenancy OCID (required for IAM resources at root compartment)"
  type        = string
  default     = ""
  # Set this in terraform.tfvars if using IAM features
}

variable "notification_email" {
  description = "Email address for OSMH notifications"
  type        = string
  default     = "platform-team@example.com"
}

variable "software_source_ids" {
  description = "List of software source OCIDs. Empty = auto-discover Oracle vendor sources"
  type        = list(string)
  default     = []
}

variable "os_version_filter" {
  description = "Filter vendor software sources by Oracle Linux version (e.g., '8' or '9')"
  type        = string
  default     = ""
}
