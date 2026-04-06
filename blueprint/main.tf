# =============================================================================
# OCI OS Management Hub - Blueprint Module
# =============================================================================
# This module creates:
# 1. IAM Dynamic Group and Policy (for OSMH agent access)
# 2. Software Source discovery (vendor sources)
# 3. Registration Profile (SOFTWARESOURCE type)
# 4. Instance discovery (tag-based)
# 5. Managed Instance Group (with registered OSMH instances)
# 6. Scheduled Job for automated patching
# 7. Notification Topic and Email Subscription
# =============================================================================
#
# EXECUTION ORDER (critical):
#   Phase 1: IAM (dynamic group + policy)
#   Phase 2: Software sources + Registration profile
#   Phase 3: Instance discovery
#   Phase 4: -- User runs OCI CLI commands manually --
#   Phase 5: Managed instance group (with OSMH managed instance OCIDs)
#   Phase 6: Scheduled jobs + Notifications
# =============================================================================

terraform {
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 5.0.0"
    }
  }
}

# =============================================================================
# Phase 1: IAM Resources
# =============================================================================

# -----------------------------------------------------------------------------
# Dynamic Group - Tag-based matching (least privilege)
# -----------------------------------------------------------------------------
resource "oci_identity_dynamic_group" "osmh_instances" {
  count = var.enable_iam ? 1 : 0

  compartment_id = var.tenancy_ocid
  name           = "${local.env_prefix}-OSMH-Instances"
  description    = "Dynamic group for OSMH managed instances in ${var.environment}"

  # Compartment-based matching
  matching_rule = "ALL {instance.compartment.id='${coalesce(var.instance_compartment_id, var.compartment_id)}'}"

  freeform_tags = local.common_tags
}

# -----------------------------------------------------------------------------
# IAM Policy - OSMH service permissions
# -----------------------------------------------------------------------------
resource "oci_identity_policy" "osmh_policy" {
  count = var.enable_iam ? 1 : 0

  compartment_id = var.tenancy_ocid
  name           = "${local.env_prefix}-OSMH-Policy"
  description    = "OS Management Hub policy for ${var.environment}"

  statements = [
    "Allow dynamic-group ${oci_identity_dynamic_group.osmh_instances[0].name} to {OSMH_MANAGED_INSTANCE_ACCESS} in compartment id ${var.compartment_id} where request.principal.id = target.managed-instance.id",
    "Allow group ${var.osmh_admin_group_name} to manage osmh-family in compartment id ${var.compartment_id}",
    "Allow group ${var.osmh_admin_group_name} to manage instance-family in compartment id ${var.compartment_id}",
    "Allow group ${var.osmh_admin_group_name} to read osmh-profiles in tenancy",
    "Allow group ${var.osmh_admin_group_name} to read osmh-software-sources in tenancy"
  ]

  freeform_tags = local.common_tags
}

# =============================================================================
# Phase 2: Software Sources + Registration Profile
# =============================================================================

# -----------------------------------------------------------------------------
# Data Source: Auto-discover Oracle Linux vendor software sources
# -----------------------------------------------------------------------------
data "oci_os_management_hub_software_sources" "vendor" {
  compartment_id       = var.tenancy_ocid != "" ? var.tenancy_ocid : var.compartment_id
  os_family            = var.os_family_versions
  arch_type            = [var.arch_type]
  software_source_type = ["VENDOR"]
}

# -----------------------------------------------------------------------------
# Registration Profile - SOFTWARESOURCE type (breaks circular dependency)
# -----------------------------------------------------------------------------
resource "oci_os_management_hub_profile" "this" {

  compartment_id     = var.compartment_id
  display_name       = "${local.env_prefix}-OSMH-Profile"
  description        = "Registration profile for ${var.environment} Oracle Linux instances"
  profile_type       = "SOFTWARESOURCE"
  os_family          = var.os_family
  arch_type          = var.arch_type
  vendor_name        = "ORACLE"
  registration_type  = "OCI_LINUX"
  is_default_profile = var.is_default_profile

  # Attach vendor software sources (auto-discovered or provided)
  software_source_ids = local.effective_software_source_ids

  freeform_tags = local.common_tags

  depends_on = [
    oci_identity_policy.osmh_policy
  ]
}

# =============================================================================
# Phase 3: Instance Discovery
# =============================================================================

# -----------------------------------------------------------------------------
# Data Source: Fetch instances by tags and RUNNING state
# -----------------------------------------------------------------------------
data "oci_core_instances" "this" {
  compartment_id = coalesce(var.instance_compartment_id, var.compartment_id)

  filter {
    name   = "state"
    values = ["RUNNING"]
  }
}

# -----------------------------------------------------------------------------
# Local Values
# -----------------------------------------------------------------------------
locals {
  # Extract instance OCIDs from discovered instances
  discovered_instance_ids = [for inst in data.oci_core_instances.this.instances : inst.id]

  # Use provided instance_ids if given, otherwise use discovered ones
  instance_ids = length(var.instance_ids) > 0 ? var.instance_ids : local.discovered_instance_ids

  # Environment-specific naming prefix
  env_prefix = upper(var.environment)

  # Auto-discovered vendor software source IDs
  auto_discovered_source_ids = length(data.oci_os_management_hub_software_sources.vendor.software_source_collection) > 0 ? [
    for src in data.oci_os_management_hub_software_sources.vendor.software_source_collection[0].items : src.id
    if src.arch_type == var.arch_type
  ] : []

  # Use provided software sources if given, otherwise use auto-discovered
  effective_software_source_ids = length(var.software_source_ids) > 0 ? var.software_source_ids : local.auto_discovered_source_ids

  # Merge freeform tags
  common_tags = merge(
    var.freeform_tags,
    {
      environment = var.environment
      managed_by  = "terraform"
      module      = "osmh"
    }
  )
}

# =============================================================================
# Phase 4: Instance Registration (Automated via Script)
# =============================================================================
# NOTE: Instance registration is performed by enabling the Oracle Cloud Agent
# "OS Management Hub Agent" plugin. This can be run automatically using local-exec.
#
# After registration, instances become OSMH "managed instances" with their
# own OCIDs (different from compute instance OCIDs).
# =============================================================================

resource "null_resource" "register_instances_windows" {
  count = var.enable_auto_registration && var.is_windows_runner ? 1 : 0

  triggers = {
    always_run = timestamp()
  }

  depends_on = [
    oci_os_management_hub_profile.this,
    oci_identity_policy.osmh_policy
  ]

  provisioner "local-exec" {
    command = "powershell.exe -ExecutionPolicy Bypass -File ${path.module}/../scripts/register_instances.ps1 -CompartmentId ${var.compartment_id} -ProfileId ${oci_os_management_hub_profile.this.id} -Region ${var.region} -InstanceCompartmentId \"${coalesce(var.instance_compartment_id, var.compartment_id)}\" -InstanceIds \"${join(",", var.instance_ids)}\""
  }
}

resource "null_resource" "register_instances_linux" {
  count = var.enable_auto_registration && !var.is_windows_runner ? 1 : 0

  triggers = {
    always_run = timestamp()
  }

  depends_on = [
    oci_os_management_hub_profile.this,
    oci_identity_policy.osmh_policy
  ]

  provisioner "local-exec" {
    command = "COMPARTMENT_ID=${var.compartment_id} PROFILE_ID=${oci_os_management_hub_profile.this.id} REGION=${var.region} INSTANCE_COMPARTMENT_ID=${coalesce(var.instance_compartment_id, var.compartment_id)} INSTANCE_IDS=\"${join(",", var.instance_ids)}\" bash ${path.module}/../scripts/register_instances.sh"
  }
}

# =============================================================================
# Phase 5: Managed Instance Group (after registration)
# =============================================================================

# -----------------------------------------------------------------------------
# Data Source: Query registered OSMH managed instances
# -----------------------------------------------------------------------------
data "oci_os_management_hub_managed_instances" "registered" {
  compartment_id = var.compartment_id
  os_family      = var.os_family_versions

  depends_on = [
    null_resource.register_instances_windows,
    null_resource.register_instances_linux
  ]
}

# -----------------------------------------------------------------------------
# Managed Instance Group - Uses OSMH managed instance OCIDs
# -----------------------------------------------------------------------------
resource "oci_os_management_hub_managed_instance_group" "this" {
  compartment_id = var.compartment_id
  display_name   = "${local.env_prefix}-Linux-Group"
  description    = "Managed instance group for ${var.environment} Oracle Linux servers"

  os_family   = var.os_family
  vendor_name = "ORACLE"
  arch_type   = var.arch_type

  # Use OSMH managed instance OCIDs (NOT compute instance OCIDs)
  managed_instance_ids = length(data.oci_os_management_hub_managed_instances.registered.managed_instance_collection) > 0 ? [
    for inst in data.oci_os_management_hub_managed_instances.registered.managed_instance_collection[0].items : inst.id
  ] : []

  # Attach software sources to the group
  software_source_ids = local.effective_software_source_ids


  freeform_tags = local.common_tags

  depends_on = [
    oci_os_management_hub_profile.this,
    data.oci_os_management_hub_managed_instances.registered
  ]
}

# =============================================================================
# Phase 6: Scheduled Jobs + Notifications
# =============================================================================

# -----------------------------------------------------------------------------
# Scheduled Job - Automated Patching (conditional)
# -----------------------------------------------------------------------------
resource "oci_os_management_hub_scheduled_job" "this" {
  count = var.enable_scheduled_job ? 1 : 0

  compartment_id = var.compartment_id
  display_name   = "${local.env_prefix}-${var.update_type == "ALL" ? "All" : "Security"}-Updates"
  description    = "Automated patching job for ${var.environment} environment"

  schedule_type       = "RECURRING"
  time_next_execution = var.time_next_execution
  recurring_rule      = "FREQ=${var.frequency};BYDAY=${var.schedule_day};INTERVAL=1"

  # Operation configuration
  operations {
    operation_type         = var.update_type == "ALL" ? "UPDATE_ALL" : "UPDATE_SECURITY"
    reboot_timeout_in_mins = var.reboot_timeout_in_mins
  }

  # Target the managed instance group
  managed_instance_group_ids = [
    oci_os_management_hub_managed_instance_group.this.id
  ]

  # Retry configuration
  retry_intervals = var.retry_intervals

  freeform_tags = local.common_tags

  depends_on = [
    oci_os_management_hub_managed_instance_group.this
  ]
}

# -----------------------------------------------------------------------------
# Notification Topic (conditional)
# -----------------------------------------------------------------------------
resource "oci_ons_notification_topic" "this" {
  count = var.enable_notifications ? 1 : 0

  compartment_id = var.compartment_id
  name           = "${local.env_prefix}-OSMH-Notifications"
  description    = "OS Management Hub notifications for ${var.environment} environment"

  freeform_tags = local.common_tags
}

# -----------------------------------------------------------------------------
# Email Subscription (conditional)
# -----------------------------------------------------------------------------
resource "oci_ons_subscription" "email" {
  count = var.enable_notifications && var.notification_email != "" ? 1 : 0

  compartment_id = var.compartment_id
  topic_id       = oci_ons_notification_topic.this[0].id
  protocol       = "EMAIL"
  endpoint       = var.notification_email

  freeform_tags = local.common_tags
}
