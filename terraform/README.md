# Terraform modules

| Folder | Target | Status |
|---|---|---|
| aws-ec2 | AWS EC2 VM + security group | complete, validate / LocalStack |
| aws-lambda | AWS Lambda + public function URL | complete, validate / LocalStack |
| azure | Azure Linux VM + network security group | complete, validate; live apply needs a subscription |
| gcp | GCP Compute VM + firewall | written, not tested |
| oracle | Oracle Cloud | design stub |

Every module takes `firewall_rules` (protocol, port, source_cidr), the same rules edited in the platform UI.

Check a module without any cloud account:

    cd terraform/azure
    terraform init -backend=false
    terraform validate

Clean up after any real apply: `terraform destroy`
