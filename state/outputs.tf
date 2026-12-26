output "backend" {
  description = "Content of backend_override.tf. Change the key in each configuration."
  value       = <<-EOT
    terraform {
      backend "s3" {
        bucket       = "${aws_s3_bucket.state.bucket}"
        key          = "NAME/terraform.tfstate"
        region       = "${var.region}"
        encrypt      = true
        use_lockfile = true${local.role_arn == null ? "" : "\n    assume_role  = { role_arn = \"${local.role_arn}\" }"}
      }
    }
  EOT
}
