# EN-US: Sets the minimum Terraform version and compatible provider ranges.
# PT-BR: Define a versão mínima do Terraform e os intervalos compatíveis dos providers.
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    # EN-US: Reads the OIDC issuer certificate thumbprint for IRSA.
    # PT-BR: Lê o thumbprint do certificado do issuer OIDC para o IRSA.
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
}
