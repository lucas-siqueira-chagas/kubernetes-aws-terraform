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

# EN-US: Restricts the Kubernetes API and defines the release and VPC network.
# PT-BR: Restringe a API do Kubernetes e define a versão e a rede da VPC.
variable "admin_cidrs" {
  description = "CIDRs autorizados a acessar a API Kubernetes e o SSH não é habilitado."
  type        = list(string)

  validation {
    condition     = length(var.admin_cidrs) > 0
    error_message = "Informe ao menos um CIDR administrativo; não exponha a API para qualquer origem."
  }
}

variable "kubernetes_version" {
  description = "Versão minor do repositório kubeadm, por exemplo 1.26."
  type        = string
  default     = "1.26"
}

variable "vpc_cidr" {
  description = "Bloco CIDR da VPC."
  type        = string
  default     = "10.30.0.0/16"
}

# EN-US: Selects the availability zones and EC2 sizes for the control plane and workers.
# PT-BR: Define as zonas de disponibilidade e os tipos EC2 do control plane e dos workers.
variable "availability_zones" {
  description = "Zonas de disponibilidade. Vazio seleciona as duas primeiras disponíveis na região."
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.availability_zones) == 0 || length(var.availability_zones) >= 2
    error_message = "Informe zero ou pelo menos duas zonas de disponibilidade."
  }
}

variable "control_plane_instance_type" {
  description = "Tipo da instância EC2 do control plane."
  type        = string
  default     = "t3.medium"
}

variable "worker_instance_type" {
  description = "Tipo das instâncias EC2 dos workers."
  type        = string
  default     = "t3.medium"
}

# EN-US: Sets the desired worker count and the Auto Scaling Group capacity bounds.
# PT-BR: Define a quantidade desejada de workers e os limites do Auto Scaling Group.
variable "worker_desired_size" {
  description = "Número desejado de workers."
  type        = number
  default     = 2
}

variable "worker_min_size" {
  description = "Número mínimo de workers."
  type        = number
  default     = 1
}

variable "worker_max_size" {
  description = "Número máximo de workers."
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
