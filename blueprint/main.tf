# =============================================================================
# OCI OS Management Hub - Blueprint Module
# =============================================================================
# This module creates:
# 1. IAM Dynamic Group and Policy (for OSMH agent access)
# 2. Software source discovery (vendor sources)
# 3. Registration Profile (SOFTWARESOURCE type)
# 4. Instance discovery and optional automated registration
# 5. Managed Instance Group (with registered OSMH instances)
# 6. Scheduled Job for automated patching
# 7. Notification Topic and Email Subscription
#
# EXECUTION ORDER:
#   Phase 1: IAM (dynamic group + policy)
#   Phase 2: Software sources + registration profile
#   Phase 3: Compute instance discovery
#   Phase 4: Optional local-exec registration script
#   Phase 5: Managed instance group (with OSMH managed instance OCIDs)
#   Phase 6: Scheduled jobs + notifications
# =============================================================================

terraform {
  required_version = ">= 1.12.0"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 10.0.0, < 11.0.0"
    }
  }
}

# =============================================================================
# Phase 1: IAM Resources
# =============================================================================

# -----------------------------------------------------------------------------
# Dynamic Group - Compartment-based matching
# -----------------------------------------------------------------------------
resource "oci_identity_dynamic_group" "osmh_instances" {
  count = (var.enable_iam && var.existing_dynamic_group_name == "") ? 1 : 0

  compartment_id = var.tenancy_ocid
  name           = "${local.env_prefix}-OSMH-Instances${var.resource_suffix}"
  description    = "Dynamic group for OSMH managed instances in ${var.environment} ${var.resource_suffix}"

  # Compartment-based matching (use explicit compartment id if provided)
  matching_rule = "ALL {instance.compartment.id = '${local.effective_compartment_id}'}"

  freeform_tags = local.common_tags

  lifecycle {
    precondition {
      condition     = var.tenancy_ocid != "" && can(regex("^ocid1\\.tenancy\\.oc1\\..+$", var.tenancy_ocid))
      error_message = "tenancy_ocid must be a valid tenancy OCID when enable_iam = true."
    }
  }
}

# -----------------------------------------------------------------------------
# IAM Policy - OSMH service permissions
# -----------------------------------------------------------------------------
// Phase 1 IAM: split policy into two guarded blocks to avoid cross-reference issues
resource "oci_identity_policy" "osmh_policy_created" {
  count = (var.enable_iam && var.existing_dynamic_group_name == "") ? 1 : 0

  compartment_id = var.tenancy_ocid
  name           = "${local.env_prefix}-OSMH-Policy${var.resource_suffix}-Created"
  description    = "OS Management Hub policy for ${var.environment} ${var.resource_suffix} (created dynamic group)"

  statements = [
    "Allow dynamic-group ${var.identity_domain_name}/${oci_identity_dynamic_group.osmh_instances[0].name} to {OSMH_MANAGED_INSTANCE_ACCESS} in tenancy where request.principal.id = target.managed-instance.id",
    "Allow group ${var.identity_domain_name}/${var.osmh_admin_group_name} to manage osmh-family in tenancy"
  ]

  freeform_tags = local.common_tags

  lifecycle {
    precondition {
      condition     = var.tenancy_ocid != "" && can(regex("^ocid1\\.tenancy\\.oc1\\..+$", var.tenancy_ocid))
      error_message = "tenancy_ocid must be a valid tenancy OCID when enable_iam = true."
    }
  }
}

resource "oci_identity_policy" "osmh_policy_existing" {
  count = (var.enable_iam && var.existing_dynamic_group_name != "") ? 1 : 0

  compartment_id = var.tenancy_ocid
  name           = "${local.env_prefix}-OSMH-Policy${var.resource_suffix}-Existing"
  description    = "OS Management Hub policy for ${var.environment} ${var.resource_suffix} (existing dynamic group)"

  statements = [
    "Allow dynamic-group ${var.identity_domain_name}/${var.existing_dynamic_group_name} to {OSMH_MANAGED_INSTANCE_ACCESS} in tenancy where request.principal.id = target.managed-instance.id",
    "Allow group ${var.identity_domain_name}/${var.osmh_admin_group_name} to manage osmh-family in tenancy"
  ]

  freeform_tags = local.common_tags

  lifecycle {
    precondition {
      condition     = var.tenancy_ocid != "" && can(regex("^ocid1\\.tenancy\\.oc1\\..+$", var.tenancy_ocid))
      error_message = "tenancy_ocid must be a valid tenancy OCID when enable_iam = true."
    }
  }
}

# =============================================================================
# Phase 2: Software Sources + Registration Profile
# =============================================================================

# -----------------------------------------------------------------------------
# Data Source: Auto-discover Oracle Linux vendor software sources
# -----------------------------------------------------------------------------
data "oci_os_management_hub_software_sources" "vendor" {
  compartment_id       = var.tenancy_ocid != "" ? var.tenancy_ocid : var.compartment_id
  os_family            = [var.os_family]
  arch_type            = [var.arch_type]
  software_source_type = ["VENDOR"]
  vendor_name          = "ORACLE"
  availability         = ["SELECTED"]
  state                = ["ACTIVE"]
}

# -----------------------------------------------------------------------------
# Registration Profile - SOFTWARESOURCE type (breaks circular dependency)
# -----------------------------------------------------------------------------
resource "oci_os_management_hub_profile" "this" {
  compartment_id     = var.compartment_id
  display_name       = "${local.env_prefix}-OSMH-Profile${var.resource_suffix}"
  description        = "Registration profile for ${var.environment} ${var.os_family} instances"
  profile_type       = "SOFTWARESOURCE"
  os_family          = var.os_family
  arch_type          = var.arch_type
  vendor_name        = "ORACLE"
  registration_type  = "OCI_LINUX"
  is_default_profile = var.is_default_profile

  # Attach vendor software sources (auto-discovered or provided)
  software_source_ids = local.effective_software_source_ids

  freeform_tags = local.common_tags

  lifecycle {
    precondition {
      condition     = length(local.effective_software_source_ids) > 0
      error_message = "No active SELECTED Oracle vendor software sources were found. Add them in OCI or set software_source_ids explicitly."
    }
  }

  depends_on = [
    oci_identity_policy.osmh_policy_created,
    oci_identity_policy.osmh_policy_existing
  ]
}

# =============================================================================
# Phase 3: Instance Discovery
# =============================================================================

# -----------------------------------------------------------------------------
# Data Source: Fetch RUNNING instances in the instance compartment
# Only query when the caller did not supply explicit instance_ids.
# -----------------------------------------------------------------------------
data "oci_core_instances" "this" {
  count = length(var.instance_ids) == 0 ? 1 : 0

  compartment_id = local.effective_compartment_id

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
  discovered_instance_ids = length(data.oci_core_instances.this) > 0 ? [
    for inst in data.oci_core_instances.this[0].instances : inst.id
  ] : []

  # Use provided instance_ids if given, otherwise use discovered ones
  instance_ids = length(var.instance_ids) > 0 ? var.instance_ids : local.discovered_instance_ids

  # Environment-specific naming prefix
  env_prefix = upper(var.environment)

  # Auto-discovered vendor software source IDs
  auto_discovered_source_ids = length(data.oci_os_management_hub_software_sources.vendor.software_source_collection) > 0 ? [
    for src in data.oci_os_management_hub_software_sources.vendor.software_source_collection[0].items : src.id
    if src.arch_type == var.arch_type && (var.os_version_filter == "" || strcontains(src.display_name, var.os_version_filter))
  ] : []

  # Use provided software sources if given, otherwise use auto-discovered
  effective_software_source_ids = length(var.software_source_ids) > 0 ? var.software_source_ids : local.auto_discovered_source_ids

  # Registered OSMH managed instance IDs. The profile filter prevents unrelated
  # instances in the same compartment/OS family from being added to this group.
  registered_managed_instance_ids = length(data.oci_os_management_hub_managed_instances.registered.managed_instance_collection) > 0 ? [
    for inst in data.oci_os_management_hub_managed_instances.registered.managed_instance_collection[0].items : inst.id
  ] : []

  # Scheduled job recurrence rule. RFC 5545/RFC 5535 compatible syntax.
  recurring_rule = var.frequency == "WEEKLY" ? "FREQ=WEEKLY;BYDAY=${var.schedule_day};INTERVAL=1" : "FREQ=MONTHLY;BYMONTHDAY=${var.schedule_month_day};INTERVAL=1"

  # Merge freeform tags
  common_tags = merge(
    var.freeform_tags,
    {
      environment = var.environment
      managed_by  = "terraform"
      module      = "osmh"
    }
  )

  # Effective compartment for instance discovery (override if provided)
  effective_compartment_id = var.instance_compartment_id != "" ? var.instance_compartment_id : var.compartment_id
}

# =============================================================================
# Phase 4: Instance Registration (Automated via Script)
# =============================================================================
# NOTE: Instance registration is performed by enabling the Oracle Cloud Agent
# "OS Management Hub Agent" plugin. This is run automatically with local-exec.
#
# Registration runs only when inputs or the bundled scripts change. It is not
# triggered by timestamp(), so an unchanged configuration does not re-register
# every instance on every apply.
# =============================================================================

resource "terraform_data" "register_instances" {
  count = var.enable_auto_registration ? 1 : 0

  triggers_replace = {
    profile_id                = oci_os_management_hub_profile.this.id
    instance_ids              = join(",", local.instance_ids)
    management_compartment_id = var.compartment_id
    instance_compartment_id   = local.effective_compartment_id
    region                    = var.region
    os_family                 = var.os_family
    script_sha256 = sha256(join("", [
      file("${path.module}/scripts/register_instances.sh"),
      file("${path.module}/scripts/register_instances.ps1")
    ]))
  }

  provisioner "local-exec" {
    command = var.is_windows_runner ? "powershell.exe -NoProfile -ExecutionPolicy Bypass -File \"${path.module}/scripts/register_instances.ps1\"" : "bash \"${path.module}/scripts/register_instances.sh\""

    environment = {
      COMPARTMENT_ID          = var.compartment_id
      PROFILE_ID              = oci_os_management_hub_profile.this.id
      REGION                  = var.region
      INSTANCE_COMPARTMENT_ID = local.effective_compartment_id
      OS_FAMILY               = var.os_family
      INSTANCE_IDS            = join(",", local.instance_ids)
    }
  }

  depends_on = [
    oci_os_management_hub_profile.this,
    oci_identity_policy.osmh_policy_created,
    oci_identity_policy.osmh_policy_existing
  ]
}

# =============================================================================
# Phase 5: Managed Instance Group (after registration)
# =============================================================================

# -----------------------------------------------------------------------------
# Data Source: Query registered OSMH managed instances for this profile
# -----------------------------------------------------------------------------
data "oci_os_management_hub_managed_instances" "registered" {
  compartment_id = var.compartment_id
  os_family      = [var.os_family]
  profile        = [oci_os_management_hub_profile.this.id]

  depends_on = [
    terraform_data.register_instances,
    oci_os_management_hub_profile.this
  ]
}

# -----------------------------------------------------------------------------
# Managed Instance Group - Uses OSMH managed instance OCIDs
# -----------------------------------------------------------------------------
resource "oci_os_management_hub_managed_instance_group" "this" {
  compartment_id = var.compartment_id
  display_name   = "${local.env_prefix}-Linux-Group${var.resource_suffix}"
  description    = "Managed instance group for ${var.environment} ${var.os_family} servers"

  os_family   = var.os_family
  vendor_name = "ORACLE"
  arch_type   = var.arch_type
  location    = "OCI_COMPUTE"

  # Use OSMH managed instance OCIDs (NOT compute instance OCIDs)
  managed_instance_ids = local.registered_managed_instance_ids

  # Attach software sources to the group
  software_source_ids = local.effective_software_source_ids

  # Connect the ONS topic so OSMH job events are delivered to subscribers
  notification_topic_id = var.enable_notifications ? oci_ons_notification_topic.this[0].id : null

  freeform_tags = local.common_tags

  lifecycle {
    ignore_changes = [defined_tags]

    precondition {
      condition     = length(local.registered_managed_instance_ids) > 0
      error_message = "No OSMH managed instances were found for profile ${oci_os_management_hub_profile.this.id}. Register at least one instance before creating the managed instance group."
    }
  }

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
  display_name   = "${local.env_prefix}-${var.update_type == "ALL" ? "All" : "Security"}-Updates${var.resource_suffix}"
  description    = "Automated patching job for ${var.environment} ${var.os_family} env"

  schedule_type       = "RECURRING"
  time_next_execution = var.time_next_execution
  recurring_rule      = local.recurring_rule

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
  name           = "${local.env_prefix}-OSMH-Notifications${var.resource_suffix}"
  description    = "OS Management Hub notifications for ${var.environment} ${var.os_family}"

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
