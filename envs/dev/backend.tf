terraform {
  # Partial configuration: supply bucket, namespace, and region through a
  # local backend.hcl file or CI -backend-config arguments.
  backend "oci" {
    key = "envs/dev/terraform.tfstate"
  }
}
