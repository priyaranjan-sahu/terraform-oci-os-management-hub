mock_provider "oci" {}

run "weekly_schedule_discovers_resources" {
  command = apply

  variables {
    compartment_id           = "ocid1.compartment.oc1..example"
    tenancy_ocid             = "ocid1.tenancy.oc1..example"
    region                   = "us-ashburn-1"
    environment              = "dev"
    resource_suffix          = "-OL9"
    os_family                = "ORACLE_LINUX_9"
    arch_type                = "X86_64"
    frequency                = "WEEKLY"
    schedule_day             = "SU"
    time_next_execution      = "2030-01-01T02:00:00Z"
    notification_email       = "ops@example.com"
    enable_auto_registration = false
  }

  override_data {
    override_during = plan
    target          = data.oci_os_management_hub_software_sources.vendor
    values = {
      software_source_collection = [
        {
          items = [
            {
              id                   = "ocid1.softwaresource.oc1..source1"
              display_name         = "Oracle Linux 9 BaseOS Latest"
              arch_type            = "X86_64"
              os_family            = "ORACLE_LINUX_9"
              software_source_type = "VENDOR"
              vendor_name          = "ORACLE"
              availability         = "SELECTED"
              state                = "ACTIVE"
            }
          ]
        }
      ]
    }
  }

  override_data {
    override_during = plan
    target          = data.oci_core_instances.this[0]
    values = {
      instances = [
        {
          id           = "ocid1.instance.oc1..target1"
          display_name = "target-1"
          state        = "RUNNING"
        }
      ]
    }
  }

  override_data {
    override_during = plan
    target          = data.oci_os_management_hub_managed_instances.registered
    values = {
      managed_instance_collection = [
        {
          items = [
            {
              id           = "ocid1.managedinstance.oc1..managed1"
              display_name = "target-1"
              status       = "NORMAL"
              os_family    = "ORACLE_LINUX_9"
              arch_type    = "X86_64"
            }
          ]
        }
      ]
    }
  }

  assert {
    condition     = oci_os_management_hub_scheduled_job.this[0].recurring_rule == "FREQ=WEEKLY;BYDAY=SU;INTERVAL=1"
    error_message = "Weekly schedule should use BYDAY."
  }

  assert {
    condition     = length(local.effective_software_source_ids) == 1 && contains(local.effective_software_source_ids, "ocid1.softwaresource.oc1..source1")
    error_message = "Vendor software source should be auto-discovered."
  }

  assert {
    condition     = length(local.instance_ids) == 1 && contains(local.instance_ids, "ocid1.instance.oc1..target1")
    error_message = "RUNNING compute instance should be discovered."
  }

  assert {
    condition     = length(oci_os_management_hub_managed_instance_group.this.managed_instance_ids) == 1
    error_message = "Managed instance group should contain the registered managed instance."
  }

  assert {
    condition     = contains(oci_identity_policy.osmh_policy_created[0].statements, "Allow dynamic-group Default/${oci_identity_dynamic_group.osmh_instances[0].name} to {OSMH_MANAGED_INSTANCE_ACCESS} in tenancy where request.principal.id = target.managed-instance.id")
    error_message = "IAM policy should use the current OSMH managed-instance access policy statement."
  }
}

run "monthly_schedule_uses_bymonthday" {
  command = plan

  variables {
    compartment_id      = "ocid1.compartment.oc1..example"
    tenancy_ocid        = "ocid1.tenancy.oc1..example"
    os_family           = "ORACLE_LINUX_9"
    arch_type           = "X86_64"
    frequency           = "MONTHLY"
    schedule_month_day  = 15
    time_next_execution = "2030-01-01T02:00:00Z"
    enable_iam          = false
  }

  override_data {
    override_during = plan
    target          = data.oci_os_management_hub_software_sources.vendor
    values = {
      software_source_collection = [
        {
          items = [
            {
              id                   = "ocid1.softwaresource.oc1..source1"
              display_name         = "Oracle Linux 9 BaseOS Latest"
              arch_type            = "X86_64"
              os_family            = "ORACLE_LINUX_9"
              software_source_type = "VENDOR"
              vendor_name          = "ORACLE"
              availability         = "SELECTED"
              state                = "ACTIVE"
            }
          ]
        }
      ]
    }
  }

  override_data {
    override_during = plan
    target          = data.oci_core_instances.this[0]
    values = {
      instances = [
        {
          id           = "ocid1.instance.oc1..target1"
          display_name = "target-1"
          state        = "RUNNING"
        }
      ]
    }
  }

  override_data {
    override_during = plan
    target          = data.oci_os_management_hub_managed_instances.registered
    values = {
      managed_instance_collection = [
        {
          items = [
            {
              id           = "ocid1.managedinstance.oc1..managed1"
              display_name = "target-1"
              status       = "NORMAL"
              os_family    = "ORACLE_LINUX_9"
              arch_type    = "X86_64"
            }
          ]
        }
      ]
    }
  }

  assert {
    condition     = oci_os_management_hub_scheduled_job.this[0].recurring_rule == "FREQ=MONTHLY;BYMONTHDAY=15;INTERVAL=1"
    error_message = "Monthly schedule should use BYMONTHDAY."
  }
}

run "explicit_instance_ids_skip_instance_discovery" {
  command = plan

  variables {
    compartment_id      = "ocid1.compartment.oc1..example"
    tenancy_ocid        = "ocid1.tenancy.oc1..example"
    os_family           = "ORACLE_LINUX_8"
    arch_type           = "X86_64"
    instance_ids        = ["ocid1.instance.oc1..explicit1"]
    time_next_execution = "2030-01-01T02:00:00Z"
    enable_iam          = false
    frequency           = "WEEKLY"
    schedule_day        = "MO"
  }

  override_data {
    override_during = plan
    target          = data.oci_os_management_hub_software_sources.vendor
    values = {
      software_source_collection = [
        {
          items = [
            {
              id                   = "ocid1.softwaresource.oc1..source8"
              display_name         = "Oracle Linux 8 BaseOS Latest"
              arch_type            = "X86_64"
              os_family            = "ORACLE_LINUX_8"
              software_source_type = "VENDOR"
              vendor_name          = "ORACLE"
              availability         = "SELECTED"
              state                = "ACTIVE"
            }
          ]
        }
      ]
    }
  }

  override_data {
    override_during = plan
    target          = data.oci_os_management_hub_managed_instances.registered
    values = {
      managed_instance_collection = [
        {
          items = [
            {
              id           = "ocid1.managedinstance.oc1..managed8"
              display_name = "explicit1"
              status       = "NORMAL"
              os_family    = "ORACLE_LINUX_8"
              arch_type    = "X86_64"
            }
          ]
        }
      ]
    }
  }

  assert {
    condition     = length(data.oci_core_instances.this) == 0
    error_message = "Explicit instance IDs should avoid querying all compute instances."
  }

  assert {
    condition     = length(local.instance_ids) == 1 && contains(local.instance_ids, "ocid1.instance.oc1..explicit1")
    error_message = "Explicit instance IDs should be used as the target list."
  }
}

run "custom_identity_domain_is_used_in_policy" {
  command = plan

  variables {
    compartment_id        = "ocid1.compartment.oc1..example"
    tenancy_ocid          = "ocid1.tenancy.oc1..example"
    os_family             = "ORACLE_LINUX_9"
    arch_type             = "X86_64"
    identity_domain_name  = "Domain-B"
    osmh_admin_group_name = "osmh-admins"
    time_next_execution   = "2030-01-01T02:00:00Z"
    enable_iam            = true
  }

  override_data {
    override_during = plan
    target          = data.oci_os_management_hub_software_sources.vendor
    values = {
      software_source_collection = [
        {
          items = [
            {
              id                   = "ocid1.softwaresource.oc1..source1"
              display_name         = "Oracle Linux 9 BaseOS Latest"
              arch_type            = "X86_64"
              os_family            = "ORACLE_LINUX_9"
              software_source_type = "VENDOR"
              vendor_name          = "ORACLE"
              availability         = "SELECTED"
              state                = "ACTIVE"
            }
          ]
        }
      ]
    }
  }

  override_data {
    override_during = plan
    target          = data.oci_core_instances.this[0]
    values = {
      instances = [
        {
          id           = "ocid1.instance.oc1..target1"
          display_name = "target-1"
          state        = "RUNNING"
        }
      ]
    }
  }

  override_data {
    override_during = plan
    target          = data.oci_os_management_hub_managed_instances.registered
    values = {
      managed_instance_collection = [
        {
          items = [
            {
              id           = "ocid1.managedinstance.oc1..managed1"
              display_name = "target-1"
              status       = "NORMAL"
              os_family    = "ORACLE_LINUX_9"
              arch_type    = "X86_64"
            }
          ]
        }
      ]
    }
  }

  assert {
    condition     = contains(oci_identity_policy.osmh_policy_created[0].statements, "Allow group Domain-B/osmh-admins to manage osmh-family in tenancy")
    error_message = "IAM policy should use the configured identity domain and admin group."
  }
}

run "invalid_month_day_is_rejected" {
  command = plan

  variables {
    compartment_id      = "ocid1.compartment.oc1..example"
    os_family           = "ORACLE_LINUX_9"
    arch_type           = "X86_64"
    software_source_ids = ["ocid1.softwaresource.oc1..source1"]
    frequency           = "MONTHLY"
    schedule_month_day  = 32
    time_next_execution = "2030-01-01T02:00:00Z"
    enable_iam          = false
  }

  expect_failures = [var.schedule_month_day]
}

run "invalid_time_is_rejected" {
  command = plan

  variables {
    compartment_id      = "ocid1.compartment.oc1..example"
    os_family           = "ORACLE_LINUX_9"
    arch_type           = "X86_64"
    software_source_ids = ["ocid1.softwaresource.oc1..source1"]
    time_next_execution = "not-a-timestamp"
    enable_iam          = false
  }

  expect_failures = [var.time_next_execution]
}
