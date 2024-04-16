# EN-US: Instantiates the reusable EKS module with the example's configurable inputs.
# PT-BR: Instancia o módulo EKS reutilizável com as entradas configuráveis deste exemplo.
module "cluster" {
  source = "../../modules/eks"

  name        = var.name
  environment = var.environment
  admin_cidrs = var.admin_cidrs

  endpoint_public_access = var.endpoint_public_access

  kubernetes_version  = var.kubernetes_version
  node_instance_types = var.node_instance_types
  node_desired_size   = var.node_desired_size
  node_min_size       = var.node_min_size
  node_max_size       = var.node_max_size
  single_nat_gateway  = var.single_nat_gateway
}

# EN-US: Returns the cluster name and API endpoint after deployment.
# PT-BR: Retorna o nome do cluster e o endpoint da API após a implantação.
output "cluster_name" {
  value = module.cluster.cluster_name
}

output "cluster_endpoint" {
  value = module.cluster.cluster_endpoint
}

# EN-US: aws-auth ConfigMap that lets Karpenter nodes join the cluster. Apply it before the
# Karpenter manifests.
# PT-BR: ConfigMap aws-auth que deixa os nodes do Karpenter entrarem no cluster. Aplique antes
# dos manifestos do Karpenter.
output "aws_auth_config_map" {
  value = module.cluster.aws_auth_config_map
}

# EN-US: Helm commands and NodePool/EC2NodeClass manifests to finish the Karpenter setup.
# Run them from a machine that can reach the cluster API. Helm does not upgrade CRDs, so they
# come from the separate karpenter-crd chart. The service account annotation is what IRSA uses
# to hand the controller its IAM role. Drift (on by default since 0.33) replaces nodes whose AMI
# no longer matches the cluster version, which is how Karpenter nodes follow an upgrade.
# PT-BR: Comandos Helm e manifestos NodePool/EC2NodeClass para concluir a instalação do
# Karpenter. Execute-os de uma máquina com acesso à API do cluster. O Helm não atualiza CRDs,
# então eles vêm do chart separado karpenter-crd. A anotação da service account é o que o IRSA
# usa para entregar a role IAM ao controller. O drift (ligado por padrão desde a 0.33) troca os
# nodes cuja AMI não corresponde mais à versão do cluster; é assim que os nodes do Karpenter
# acompanham um upgrade.
output "karpenter_helm_command" {
  value = join(" ", [
    "helm upgrade --install karpenter-crd oci://public.ecr.aws/karpenter/karpenter-crd",
    "--version ${var.karpenter_version}",
    "--namespace kube-system",
    "--wait &&",
    "helm upgrade --install karpenter oci://public.ecr.aws/karpenter/karpenter",
    "--version ${var.karpenter_version}",
    "--namespace kube-system",
    "--set settings.clusterName=${module.cluster.cluster_name}",
    "--set settings.interruptionQueue=${module.cluster.karpenter_interruption_queue_name}",
    "--set 'serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn=${module.cluster.karpenter_controller_role_arn}'",
    "--set replicas=${var.node_min_size >= 2 ? 2 : 1}",
    "--wait",
  ])
}

output "karpenter_manifests" {
  value = templatefile("${path.module}/karpenter/nodepool.yaml.tftpl", {
    node_role_name = module.cluster.karpenter_node_role_name
    discovery_tag  = module.cluster.karpenter_discovery_tag
    cpu_limit      = var.karpenter_cpu_limit
    capacity_types = var.karpenter_capacity_types
  })
}

# EN-US: Commands and manifests to install the ingress stack: ALB (AWS Load Balancer Controller)
# in front of Traefik. Run them in order from a machine that can reach the cluster API.
# PT-BR: Comandos e manifestos para instalar a camada de entrada: ALB (AWS Load Balancer
# Controller) na frente do Traefik. Execute-os em ordem de uma máquina com acesso à API.
locals {
  alb_allowed_cidrs = length(var.alb_allowed_cidrs) > 0 ? var.alb_allowed_cidrs : var.admin_cidrs
}

output "ingress_install_commands" {
  value = <<-EOT
    helm upgrade --install aws-load-balancer-controller aws-load-balancer-controller --repo https://aws.github.io/eks-charts --version ${var.load_balancer_controller_version} --namespace kube-system --set clusterName=${module.cluster.cluster_name} --set region=${var.region} --set vpcId=${module.cluster.vpc_id} --set serviceAccount.name=${module.cluster.load_balancer_controller_service_account} --set 'serviceAccount.annotations.eks\.amazonaws\.com/role-arn=${module.cluster.load_balancer_controller_role_arn}' --set defaultTargetType=ip --wait
    kubectl create namespace traefik --dry-run=client -o yaml | kubectl apply -f -
    kubectl label namespace traefik elbv2.k8s.aws/pod-readiness-gate-inject=enabled --overwrite
    helm upgrade --install traefik traefik --repo https://traefik.github.io/charts --version ${var.traefik_version} --namespace traefik --values ${abspath(path.module)}/ingress/traefik-values.yaml --set "ports.web.forwardedHeaders.trustedIPs={${module.cluster.vpc_cidr}}" --wait
  EOT
}

output "ingress_manifests" {
  value = templatefile("${path.module}/ingress/alb-ingress.yaml.tftpl", {
    load_balancer_name = module.cluster.cluster_name
    inbound_cidrs      = join(",", local.alb_allowed_cidrs)
  })
}
