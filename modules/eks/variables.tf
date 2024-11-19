# EN-US: Cluster naming inputs used to identify and tag the deployed resources.
# PT-BR: Entradas de identificação do cluster usadas para nomear e etiquetar os recursos.
variable "name" {
  description = "Prefixo para os recursos do cluster."
  type        = string
}

variable "environment" {
  description = "Ambiente usado na nomenclatura e nas tags (por exemplo, dev ou prod)."
  type        = string
}

# EN-US: Restricts public API endpoint access to the supplied administrator CIDRs.
# PT-BR: Restringe o endpoint público da API aos CIDRs administrativos informados.
variable "admin_cidrs" {
  description = "CIDRs autorizados a acessar o endpoint público da API Kubernetes."
  type        = list(string)

  validation {
    condition     = length(var.admin_cidrs) > 0
    error_message = "Informe ao menos um CIDR administrativo; não exponha a API para qualquer origem."
  }
}

# EN-US: Exposes the Kubernetes API publicly, restricted to admin_cidrs, so kubectl works
# from outside the VPC. The private endpoint stays enabled for nodes and in-VPC clients.
# PT-BR: Expõe a API do Kubernetes publicamente, restrita a admin_cidrs, para o kubectl
# funcionar de fora da VPC. O endpoint privado continua ativo para nodes e clientes na VPC.
variable "endpoint_public_access" {
  description = "Habilita o endpoint público da API, limitado a admin_cidrs."
  type        = bool
  default     = true
}

# EN-US: Selects the Kubernetes release and network range used by the EKS VPC.
# PT-BR: Define a versão do Kubernetes e a faixa de rede usada pela VPC do EKS.
variable "kubernetes_version" {
  description = "Versão minor do Kubernetes suportada pelo EKS, por exemplo 1.31."
  type        = string
  default     = "1.31"
}

variable "vpc_cidr" {
  description = "Bloco CIDR da VPC."
  type        = string
  default     = "10.20.0.0/16"
}

# EN-US: Controls the availability zones and NAT Gateway cost/resilience trade-off.
# PT-BR: Controla as zonas de disponibilidade e a relação entre custo e resiliência do NAT.
variable "availability_zones" {
  description = "Zonas de disponibilidade. Vazio seleciona as duas primeiras disponíveis na região."
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.availability_zones) == 0 || (length(var.availability_zones) >= 2 && length(var.availability_zones) <= 8)
    error_message = "Informe zero ou de duas a oito zonas de disponibilidade."
  }
}

variable "single_nat_gateway" {
  description = "Usa um NAT Gateway para economizar; false cria um por zona."
  type        = bool
  default     = true
}

# EN-US: Configures the EC2 capacity of the managed EKS worker node group.
# PT-BR: Configura a capacidade EC2 do grupo gerenciado de workers do EKS.
variable "node_instance_types" {
  description = "Tipos de instância para o managed node group."
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_desired_size" {
  description = "Número desejado de nodes."
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Número mínimo de nodes."
  type        = number
  default     = 1
}

variable "node_max_size" {
  description = "Número máximo de nodes."
  type        = number
  default     = 3
}

# EN-US: Adds user-defined tags to supported resources in this module.
# PT-BR: Adiciona tags definidas pelo usuário aos recursos compatíveis deste módulo.
variable "tags" {
  description = "Tags adicionais aplicadas aos recursos que aceitam tags."
  type        = map(string)
  default     = {}
}
