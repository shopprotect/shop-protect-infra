terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Bucket criado pelo bootstrap (bootstrap/aws-bootstrap.sh). use_lockfile dispensa DynamoDB.
  backend "s3" {
    bucket       = "shop-protect-tfstate-237553821180"
    key          = "hml/terraform.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region

  # A conta está numa AWS Organization cuja SCP só libera us-east-2 (ADR 008 da API).
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      Project     = "shop-protect"
      Environment = "hml"
      ManagedBy   = "terraform"
      Repository  = "shopprotect/shop-protect-infra"
    }
  }
}
