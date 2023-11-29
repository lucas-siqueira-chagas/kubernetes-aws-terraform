# EN-US: Exposes the cluster identity and public Kubernetes API endpoint.
# PT-BR: Expõe a identificação do cluster e o endpoint público da API Kubernetes.
output "cluster_name" {
  description = "Nome lógico do cluster."
  value       = local.name
}

output "api_endpoint" {
  description = "Endpoint público da API Kubernetes (porta 6443)."
  value       = "https://${aws_eip.control_plane.public_ip}:6443"
}

# EN-US: Exposes instance and Auto Scaling Group identifiers for administration.
# PT-BR: Expõe os identificadores das instâncias e do Auto Scaling Group para administração.
output "control_plane_instance_id" {
  description = "ID da instância EC2 do control plane."
  value       = aws_instance.control_plane.id
}

output "control_plane_public_ip" {
  description = "Elastic IP do control plane."
  value       = aws_eip.control_plane.public_ip
}

output "worker_autoscaling_group_name" {
  description = "Nome do Auto Scaling Group dos workers."
  value       = aws_autoscaling_group.workers.name
}

# EN-US: Exposes the VPC identifier for integrations with other AWS resources.
# PT-BR: Expõe o identificador da VPC para integrações com outros recursos AWS.
output "vpc_id" {
  description = "ID da VPC criada pelo módulo."
  value       = aws_vpc.this.id
}
