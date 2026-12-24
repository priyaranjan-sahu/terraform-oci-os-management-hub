# =============================================================================
# OCI OS Management Hub - Outputs
# =============================================================================

# -----------------------------------------------------------------------------
# IAM Outputs
# -----------------------------------------------------------------------------
output "dynamic_group_id" {
  description = "OCID of the IAM dynamic group"
  value       = length(oci_identity_dynamic_group.osmh_instances) > 0 ? oci_identity_dynamic_group.osmh_instances[0].id : null
}

output "dynamic_group_name" {
  description = "Name of the IAM dynamic group"
  value       = var.existing_dynamic_group_name != "" ? var.existing_dynamic_group_name : (length(oci_identity_dynamic_group.osmh_instances) > 0 ? oci_identity_dynamic_group.osmh_instances[0].name : null)
}

output "policy_id" {
  description = "OCID of the IAM policy"
  value = var.enable_iam ? coalesce(
    length(oci_identity_policy.osmh_policy_created) > 0 ? oci_identity_policy.osmh_policy_created[0].id : null,
    length(oci_identity_policy.osmh_policy_existing) > 0 ? oci_identity_policy.osmh_policy_existing[0].id : null
  ) : null
}

output "policy_name" {
  description = "Name of the IAM policy"
  value = var.enable_iam ? coalesce(
    length(oci_identity_policy.osmh_policy_created) > 0 ? oci_identity_policy.osmh_policy_created[0].name : null,
    length(oci_identity_policy.osmh_policy_existing) > 0 ? oci_identity_policy.osmh_policy_existing[0].name : null
  ) : null
}

# -----------------------------------------------------------------------------
# Registration Profile Outputs
# -----------------------------------------------------------------------------
output "profile_id" {
  description = "OCID of the registration profile"
  value       = oci_os_management_hub_profile.this.id
}

output "profile_name" {
  description = "Display name of the registration profile"
  value       = oci_os_management_hub_profile.this.display_name
}

# -----------------------------------------------------------------------------
# Software Source Outputs
# -----------------------------------------------------------------------------
output "effective_software_source_ids" {
  description = "Software source OCIDs in use (auto-discovered or provided)"
  value       = local.effective_software_source_ids
}

output "auto_discovered_source_ids" {
  description = "Auto-discovered vendor software source OCIDs"
  value       = local.auto_discovered_source_ids
}

output "auto_discovered_source_count" {
  description = "Number of auto-discovered vendor software sources"
  value       = length(local.auto_discovered_source_ids)
}

# -----------------------------------------------------------------------------
# Instance Discovery Outputs
# -----------------------------------------------------------------------------
output "discovered_instance_ids" {
  description = "List of discovered compute instance OCIDs"
  value       = local.discovered_instance_ids
}

output "instance_ids" {
  description = "List of compute instance OCIDs used (discovered or provided)"
  value       = local.instance_ids
}

output "registered_osmh_instance_ids" {
  description = "List of registered OSMH managed instance OCIDs"
  value       = length(data.oci_os_management_hub_managed_instances.registered.managed_instance_collection) > 0 ? [for inst in data.oci_os_management_hub_managed_instances.registered.managed_instance_collection[0].items : inst.id] : []
}

output "registered_osmh_instance_count" {
  description = "Number of registered OSMH managed instances"
  value       = length(data.oci_os_management_hub_managed_instances.registered.managed_instance_collection) > 0 ? length(data.oci_os_management_hub_managed_instances.registered.managed_instance_collection[0].items) : 0
}

# -----------------------------------------------------------------------------
# Managed Instance Group Outputs
# -----------------------------------------------------------------------------
output "group_id" {
  description = "OCID of the managed instance group"
  value       = oci_os_management_hub_managed_instance_group.this.id
}

output "group_name" {
  description = "Display name of the managed instance group"
  value       = oci_os_management_hub_managed_instance_group.this.display_name
}

# -----------------------------------------------------------------------------
# Scheduled Job Outputs
# -----------------------------------------------------------------------------
output "job_id" {
  description = "OCID of the scheduled job"
  value       = var.enable_scheduled_job ? oci_os_management_hub_scheduled_job.this[0].id : null
}

output "job_name" {
  description = "Display name of the scheduled job"
  value       = var.enable_scheduled_job ? oci_os_management_hub_scheduled_job.this[0].display_name : null
}

# -----------------------------------------------------------------------------
# Notification Outputs
# -----------------------------------------------------------------------------
output "notification_topic_id" {
  description = "OCID of the notification topic"
  value       = var.enable_notifications ? oci_ons_notification_topic.this[0].id : null
}

output "notification_topic_name" {
  description = "Name of the notification topic"
  value       = var.enable_notifications ? oci_ons_notification_topic.this[0].name : null
}

output "email_subscription_id" {
  description = "OCID of the email subscription"
  value       = var.enable_notifications && var.notification_email != "" ? oci_ons_subscription.email[0].id : null
}
