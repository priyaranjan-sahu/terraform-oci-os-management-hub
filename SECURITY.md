# Security Policy

## Supported versions

Security fixes are applied to the latest release on the `main` branch.

## Reporting a vulnerability

Please do not open a public GitHub issue for security vulnerabilities.

Report suspected vulnerabilities using GitHub's private vulnerability reporting for this repository, or contact the maintainer privately through GitHub. Include:

- A description of the issue and affected files or versions
- Steps to reproduce or a proof of concept
- Potential impact
- Any suggested remediation

Please redact real OCI OCIDs, credentials, private keys, state files, and personal information from reports and logs.

## Security expectations for users

- Store Terraform state remotely with versioning, encryption, and least-privilege access.
- Never commit `terraform.tfvars`, `backend.hcl`, state files, plan files, or private keys.
- Use dedicated OCI credentials with the minimum permissions needed.
- Prefer short-lived federation/workload identity credentials over long-lived API keys where supported by your OCI tenancy.
- Enable required reviewers and branch protection before relying on automated applies.
- Review `terraform plan` output before applying IAM, registration, or scheduling changes.

This project is provided under the MIT License and is not an official Oracle-supported product.
