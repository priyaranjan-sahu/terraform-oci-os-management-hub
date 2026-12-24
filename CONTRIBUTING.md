# Contributing

Thanks for considering a contribution to `terraform-oci-os-management-hub`.

## Development workflow

1. Fork the repository and create a feature branch from `main`.
2. Make focused changes with clear commit messages.
3. Run the offline validation suite (no OCI credentials required):

   ```bash
   terraform fmt -check -recursive
   terraform -chdir=blueprint init -backend=false
   terraform -chdir=blueprint validate
   terraform -chdir=blueprint test
   terraform -chdir=envs/dev init -backend=false -lockfile=readonly
   terraform -chdir=envs/dev validate
   ```

4. Update README input/output tables and `CHANGELOG.md` when behavior or configuration changes.
5. Open a pull request describing the motivation, changes, and validation performed.

## Repository rules

- Never commit real OCIDs, user emails, API keys, private keys, Terraform state, plans, `terraform.tfvars`, or `backend.hcl`.
- Use example OCIDs and `example.com` email addresses in documentation and tests.
- Keep resource behavior safe by default. Destructive or live-cloud actions must be explicit and documented.
- New inputs should include descriptions, types, and validation where practical.
- New resources or logic should be covered by mocked `terraform test` cases when possible.
- Keep GitHub Actions pinned to commit SHAs.

## Reporting bugs and requesting features

Use GitHub issues and include:

- Terraform version and OCI provider version
- Relevant module configuration with secrets and OCIDs removed
- Expected and actual behavior
- Validation or plan output with sensitive values redacted

## Security issues

Do not open a public issue for security vulnerabilities. Follow [SECURITY.md](SECURITY.md).
