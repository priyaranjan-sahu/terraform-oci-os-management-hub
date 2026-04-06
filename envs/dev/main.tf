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
  environment    = var.environment
  compartment_id = var.compartment_id
  tenancy_ocid   = var.tenancy_ocid

  # Instance Targeting
  instance_compartment_id = var.instance_compartment_id
  instance_ids            = var.instance_ids

  # IAM Configuration
  enable_iam            = var.enable_iam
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
  arch_type = var.arch_type

  # Auto Registration
  enable_auto_registration = var.enable_auto_registration
  is_windows_runner        = var.is_windows_runner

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
