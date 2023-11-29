# EN-US: Sets the minimum Terraform version and compatible AWS provider range.
# PT-BR: Define a versão mínima do Terraform e o intervalo compatível do provider AWS.
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}
