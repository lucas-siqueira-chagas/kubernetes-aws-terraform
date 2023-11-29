# EN-US: AWS deployment location and naming inputs. The environment is required
# and is included in the names and tags applied to the cluster resources.
# PT-BR: Região e identificação da implantação na AWS. O ambiente é obrigatório
# e é incluído nos nomes e nas tags aplicadas aos recursos do cluster.
variable "region" {
  type        = string
  description = "Região AWS."
}

variable "name" {
  type        = string
  description = "Nome base dos recursos."
  default     = "k8s"
}

# EN-US: Deployment environment, such as dev, staging or prod.
# PT-BR: Ambiente da implantação, como dev, staging ou prod.
variable "environment" {
  type        = string
  description = "Ambiente, por exemplo dev, staging ou prod."
}

# EN-US: Public source CIDR ranges allowed to reach the Kubernetes API.
# Use a narrow administrator range rather than opening access to everyone.
# PT-BR: Faixas CIDR de origem autorizadas a acessar a API do Kubernetes.
# Use uma faixa restrita aos administradores em vez de liberar acesso geral.
variable "admin_cidrs" {
  type        = list(string)
  description = "CIDRs autorizados a acessar a API Kubernetes."
}

# EN-US: Kubernetes minor release installed on the control plane and workers.
# PT-BR: Versão minor do Kubernetes instalada no control plane e nos workers.
variable "kubernetes_version" {
  type        = string
  description = "Versão minor do repositório kubeadm."
  default     = "1.26"
}

# EN-US: EC2 instance sizes for the control plane and worker nodes.
# PT-BR: Tipos de instância EC2 do control plane e dos nós de trabalho.
variable "control_plane_instance_type" {
  type        = string
  description = "Tipo EC2 do control plane."
  default     = "t3.medium"
}

variable "worker_instance_type" {
  type        = string
  description = "Tipo EC2 dos workers."
  default     = "t3.medium"
}

# EN-US: Worker Auto Scaling Group capacity bounds and initial desired size.
# The desired size must remain between the configured minimum and maximum.
# PT-BR: Limites de capacidade e quantidade inicial desejada do Auto Scaling
# Group dos workers. A quantidade desejada deve ficar entre o mínimo e o máximo.
variable "worker_desired_size" {
  type        = number
  description = "Quantidade desejada de workers."
  default     = 2
}

variable "worker_min_size" {
  type        = number
  description = "Quantidade mínima de workers."
  default     = 1
}

variable "worker_max_size" {
  type        = number
  description = "Quantidade máxima de workers."
  default     = 3
}
