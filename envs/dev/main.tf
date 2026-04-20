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

module "osmh_ol8" {
  source = "../../blueprint"

  # Environment Configuration
  environment     = var.environment
  compartment_id  = var.compartment_id
  tenancy_ocid    = var.tenancy_ocid
  resource_suffix = "-OL8"

  # Instance Targeting
  instance_compartment_id = var.instance_compartment_id
  instance_ids            = var.instance_ids

  # IAM Configuration (Using existing dynamic group)
  enable_iam                  = var.enable_iam
  existing_dynamic_group_name = var.existing_dynamic_group_name
  osmh_admin_group_name       = "Administrators"
  is_default_profile          = false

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

  # OS Family
  os_family = "ORACLE_LINUX_8"

  # Software Sources
  software_source_ids = var.software_source_ids_ol8

  # Tags
  freeform_tags = {
    project     = "os-management-hub"
    environment = "dev"
    managed_by  = "terraform"
    os_version  = "8"
  }
}

module "osmh_ol9" {
  source = "../../blueprint"

  # Environment Configuration
  environment     = var.environment
  compartment_id  = var.compartment_id
  tenancy_ocid    = var.tenancy_ocid
  resource_suffix = "-OL9"

  # Instance Targeting
  instance_compartment_id = var.instance_compartment_id
  instance_ids            = var.instance_ids

  # IAM Configuration (Disabled - shared with OL8)
  enable_iam            = false
  osmh_admin_group_name = "Administrators"
  is_default_profile    = false

  # Notification Configuration (Using OL8 topic)
  enable_notifications = false
  notification_email   = ""

  # Scheduled Job Configuration
  enable_scheduled_job   = true
  update_type            = "ALL"
  frequency              = "WEEKLY"
  schedule_day           = "WE" # Different day for OL9
  time_next_execution    = var.time_next_execution
  reboot_timeout_in_mins = 30
  retry_intervals        = [5, 10, 15]

  # Architecture
  arch_type = var.arch_type

  # Auto Registration
  enable_auto_registration = var.enable_auto_registration
  is_windows_runner        = var.is_windows_runner

  # OS Family
  os_family = "ORACLE_LINUX_9"

  # Software Sources
  software_source_ids = var.software_source_ids_ol9

  # Tags
  freeform_tags = {
    project     = "os-management-hub"
    environment = "dev"
    managed_by  = "terraform"
    os_version  = "9"
  }
}

# -----------------------------------------------------------------------------
# Variables for DEV environment
# -----------------------------------------------------------------------------
