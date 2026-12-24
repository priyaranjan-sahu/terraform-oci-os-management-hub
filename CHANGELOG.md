# Changelog

## Unreleased

### Added

- Added offline mocked-provider tests under `blueprint/tests/plan.tftest.hcl`.
- Added OCI native Object Storage backend configuration for the example environment (`envs/dev/backend.tf` and `backend.hcl.example`).
- Added variable validation for OCIDs, emails, RFC 3339 timestamps, retry intervals, reboot timeout, and schedule day of month.
- Added resource preconditions for IAM tenancy OCID, discovered software sources, and registered managed instances.
- Added `identity_domain_name` and `osmh_admin_group_name` environment variables.
- Added Dependabot configuration, contributing and security guides.

### Changed

- Upgraded Terraform requirement to `>= 1.12.0` and CI to Terraform `1.17.3`.
- Upgraded OCI provider constraint to `>= 10.0.0, < 11.0.0` and refreshed the example environment lock file.
- Updated OS Management Hub IAM policy statements to the official `{OSMH_MANAGED_INSTANCE_ACCESS}` policy syntax.
- Replaced `null_resource` with `terraform_data` and removed the `timestamp()` trigger so registration is stable across applies.
- Made the example environment use the OCI native remote state backend and made CI plan/apply use saved plans with environment protection.
- Added offline CI checks for formatting, module validation/tests, and example validation; all OCI-dependent jobs are gated on configured backend variables.
- Filtered registered managed instances by the module's registration profile.
- Updated registration scripts to target specific instance display names, wait for target records, attach only matching instances, and exit non-zero when targets are incomplete.
- Fixed monthly scheduling to use `BYMONTHDAY` with `schedule_month_day`.
- Moved registration scripts into `blueprint/scripts/`.
- Updated README and manual console setup guidance for current provider versions, policy syntax, remote state, and offline testing.

### Removed

- Removed the stale `blueprint/.terraform.lock.hcl` file from the reusable module.

### Fixed

- Explicit `instance_ids` no longer trigger an unnecessary Compartment-wide compute instance discovery query.
- Monthly schedules no longer incorrectly use weekly `BYDAY` rules.
- Default `is_windows_runner` is now `false` for portability.
