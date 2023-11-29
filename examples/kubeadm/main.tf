# EN-US: Instantiates the self-managed kubeadm module with configurable cluster inputs.
# PT-BR: Instancia o módulo kubeadm autogerenciado com as entradas configuráveis do cluster.
module "cluster" {
  source = "../../modules/kubeadm"

  name        = var.name
  environment = var.environment
  admin_cidrs = var.admin_cidrs

  kubernetes_version          = var.kubernetes_version
  control_plane_instance_type = var.control_plane_instance_type
  worker_instance_type        = var.worker_instance_type
  worker_desired_size         = var.worker_desired_size
  worker_min_size             = var.worker_min_size
  worker_max_size             = var.worker_max_size
}

# EN-US: Returns cluster, API and worker capacity identifiers after deployment.
# PT-BR: Retorna a identificação do cluster, da API e da capacidade dos workers após a implantação.
output "cluster_name" {
  value = module.cluster.cluster_name
}

output "api_endpoint" {
  value = module.cluster.api_endpoint
}

output "control_plane_instance_id" {
  value = module.cluster.control_plane_instance_id
}

output "worker_autoscaling_group_name" {
  value = module.cluster.worker_autoscaling_group_name
}
