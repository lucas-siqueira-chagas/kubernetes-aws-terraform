# EN-US: Declares the Terraform and provider requirements for this example (tls is used by the module for IRSA).
# PT-BR: Declara os requisitos de Terraform e dos providers deste exemplo (o tls é usado pelo módulo para o IRSA).
terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
}

# EN-US: Configures the AWS provider using the region supplied as an input variable.
# PT-BR: Configura o provider AWS com a região informada por uma variável de entrada.
provider "aws" {
  region = var.region
}
