# EN-US: Exposes the EKS cluster identity and Kubernetes API connection details.
# PT-BR: Expõe a identificação do cluster EKS e os dados de conexão com a API Kubernetes.
output "cluster_name" {
  description = "Nome do cluster EKS."
  value       = aws_eks_cluster.this.name
}

output "cluster_endpoint" {
  description = "Endpoint da API Kubernetes."
  value       = aws_eks_cluster.this.endpoint
}

output "cluster_certificate_authority_data" {
  description = "Certificado da autoridade certificadora do cluster."
  value       = aws_eks_cluster.this.certificate_authority[0].data
}

# EN-US: Exposes the VPC and private subnet identifiers for downstream integrations.
# PT-BR: Expõe os IDs da VPC e das sub-redes privadas para integrações posteriores.
output "vpc_id" {
  description = "ID da VPC criada pelo módulo."
  value       = aws_vpc.this.id
}

output "private_subnet_ids" {
  description = "IDs das sub-redes privadas dos nodes."
  value       = values(aws_subnet.private)[*].id
}

# EN-US: Values needed to install the Karpenter chart and render its EC2NodeClass.
# PT-BR: Valores necessários para instalar o chart do Karpenter e gerar seu EC2NodeClass.
output "karpenter_node_role_name" {
  description = "Role IAM usada pelos nodes criados pelo Karpenter."
  value       = aws_iam_role.karpenter_node.name
}

output "karpenter_interruption_queue_name" {
  description = "Fila SQS de eventos de interrupção consumida pelo Karpenter."
  value       = aws_sqs_queue.karpenter.name
}

output "karpenter_controller_role_arn" {
  description = "Role IAM do controller do Karpenter (assumida via IRSA)."
  value       = aws_iam_role.karpenter_controller.arn
}

output "karpenter_discovery_tag" {
  description = "Valor da tag karpenter.sh/discovery nas subnets privadas e no security group do cluster."
  value       = local.name
}

# EN-US: Values needed to install the AWS Load Balancer Controller chart.
# PT-BR: Valores necessários para instalar o chart do AWS Load Balancer Controller.
output "load_balancer_controller_role_arn" {
  description = "Role IAM do AWS Load Balancer Controller (assumida via IRSA)."
  value       = aws_iam_role.load_balancer_controller.arn
}

output "load_balancer_controller_service_account" {
  description = "Service account (namespace kube-system) associada à role do controller."
  value       = local.lbc_service_account
}

output "vpc_cidr" {
  description = "Bloco CIDR da VPC (usado, por exemplo, para confiar em headers X-Forwarded-* do ALB)."
  value       = aws_vpc.this.cidr_block
}

# EN-US: aws-auth ConfigMap with both node roles. Without it, nodes launched by Karpenter cannot
# join the cluster. It includes the managed node group role, which EKS had already added, so
# applying it keeps those nodes working.
# PT-BR: ConfigMap aws-auth com as duas roles de nodes. Sem ele, os nodes criados pelo Karpenter
# não conseguem entrar no cluster. Ele inclui a role do managed node group, que o EKS já tinha
# adicionado, então aplicá-lo mantém esses nodes funcionando.
output "aws_auth_config_map" {
  description = "Manifesto do ConfigMap aws-auth com as roles do node group e do Karpenter."
  value = yamlencode({
    apiVersion = "v1"
    kind       = "ConfigMap"
    metadata   = { name = "aws-auth", namespace = "kube-system" }
    data = {
      mapRoles = yamlencode([
        for role_arn in [aws_iam_role.nodes.arn, aws_iam_role.karpenter_node.arn] : {
          rolearn  = role_arn
          username = "system:node:{{EC2PrivateDNSName}}"
          groups   = ["system:bootstrappers", "system:nodes"]
        }
      ])
    }
  })
}
