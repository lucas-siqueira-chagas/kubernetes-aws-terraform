# EN-US: AWS region and resource naming inputs for the example deployment.
# PT-BR: Região AWS e entradas de nomenclatura dos recursos deste exemplo.
variable "region" {
  type        = string
  description = "Região AWS."
}

variable "name" {
  type        = string
  description = "Nome base dos recursos."
  default     = "k8s"
}

# EN-US: Deployment environment and administrator CIDRs for the EKS API endpoint.
# PT-BR: Ambiente da implantação e CIDRs administrativos autorizados no endpoint da API EKS.
variable "environment" {
  type        = string
  description = "Ambiente, por exemplo dev, staging ou prod."
}

variable "admin_cidrs" {
  type        = list(string)
  description = "CIDRs de saída autorizados a acessar a API do cluster."
}

# EN-US: Enables the public API endpoint (limited to admin_cidrs) for kubectl from your machine.
# PT-BR: Habilita o endpoint público da API (limitado a admin_cidrs) para o kubectl da sua máquina.
variable "endpoint_public_access" {
  type        = bool
  description = "Habilita o endpoint público da API, limitado a admin_cidrs."
  default     = true
}

# EN-US: Kubernetes release and EC2 instance types used by the managed node group.
# PT-BR: Versão do Kubernetes e tipos EC2 usados pelo grupo gerenciado de nodes.
variable "kubernetes_version" {
  type        = string
  description = "Versão minor do Kubernetes suportada pelo EKS. As versões dos charts abaixo foram escolhidas para a 1.33. Suba uma versão minor por vez."
  default     = "1.33"
}

variable "node_instance_types" {
  type        = list(string)
  description = "Tipos EC2 do managed node group."
  default     = ["t3.medium"]
}

# EN-US: Desired worker capacity and scaling limits for the managed node group.
# PT-BR: Capacidade desejada e limites de escala do grupo gerenciado de workers.
variable "node_desired_size" {
  type        = number
  description = "Quantidade desejada de nodes."
  default     = 2
}

variable "node_min_size" {
  type        = number
  description = "Quantidade mínima de nodes."
  default     = 1
}

variable "node_max_size" {
  type        = number
  description = "Quantidade máxima de nodes."
  default     = 3
}

# EN-US: Selects a lower-cost single NAT Gateway or one NAT Gateway per AZ.
# PT-BR: Escolhe um NAT Gateway mais econômico ou um NAT Gateway por zona de disponibilidade.
variable "single_nat_gateway" {
  type        = bool
  description = "Usa um NAT Gateway para reduzir custo; false cria um por AZ."
  default     = true
}

# EN-US: Karpenter chart version and limits for the nodes it may create.
# PT-BR: Versão do chart do Karpenter e limites dos nodes que ele pode criar.
variable "karpenter_version" {
  type        = string
  description = "Versão do chart do Karpenter (sem o prefixo v desde a 0.35). A 1.6 usa as APIs v1 (NodePool/EC2NodeClass) e é a primeira com suporte ao Kubernetes 1.33."
  default     = "1.6.1"
}

variable "karpenter_cpu_limit" {
  type        = number
  description = "Total máximo de vCPUs que o NodePool do Karpenter pode provisionar."
  default     = 16
}

variable "karpenter_capacity_types" {
  type        = list(string)
  description = "Tipos de capacidade do NodePool: on-demand e/ou spot."
  default     = ["on-demand"]

  validation {
    condition     = length(var.karpenter_capacity_types) > 0 && alltrue([for t in var.karpenter_capacity_types : contains(["on-demand", "spot"], t)])
    error_message = "Use \"on-demand\", \"spot\" ou ambos."
  }
}

# EN-US: Chart versions for the ingress stack (AWS Load Balancer Controller + Traefik).
# PT-BR: Versões dos charts da camada de entrada (AWS Load Balancer Controller + Traefik).
variable "load_balancer_controller_version" {
  type        = string
  description = "Versão do chart aws-load-balancer-controller. Ao mudar, atualize também a policy IAM do módulo."
  default     = "1.6.2"
}

variable "traefik_version" {
  type        = string
  description = "Versão do chart traefik (25.0.0 = Traefik v2.10.5). O chart instala os CRDs do Traefik."
  default     = "25.0.0"
}

variable "alb_allowed_cidrs" {
  type        = list(string)
  description = "CIDRs autorizados a acessar o ALB. Vazio usa admin_cidrs; [\"0.0.0.0/0\"] abre para a internet."
  default     = []
}
