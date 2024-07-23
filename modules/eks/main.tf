# EN-US: Looks up available zones and builds shared names, zone selection and tags.
# PT-BR: Consulta as zonas disponíveis e monta nomes, seleção de zonas e tags compartilhadas.
data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name = "${var.name}-${var.environment}"
  availability_zones = length(var.availability_zones) > 0 ? var.availability_zones : slice(
    data.aws_availability_zones.available.names,
    0,
    2
  )
  tags = merge(var.tags, {
    Environment = var.environment
    ManagedBy   = "Terraform"
    Project     = var.name
  })
}

# EN-US: Creates the VPC and public/private subnets used by the EKS cluster.
# PT-BR: Cria a VPC e as sub-redes públicas/privadas usadas pelo cluster EKS.
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.tags, { Name = "${local.name}-vpc" })
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(local.tags, { Name = "${local.name}-igw" })
}

resource "aws_subnet" "public" {
  for_each = { for index, az in local.availability_zones : tostring(index) => az }

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.value
  cidr_block              = cidrsubnet(var.vpc_cidr, 4, tonumber(each.key))
  map_public_ip_on_launch = true

  tags = merge(local.tags, {
    Name                     = "${local.name}-public-${each.value}"
    "kubernetes.io/role/elb" = "1"
  })
}

resource "aws_subnet" "private" {
  for_each = { for index, az in local.availability_zones : tostring(index) => az }

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.value
  cidr_block              = cidrsubnet(var.vpc_cidr, 4, 8 + tonumber(each.key))
  map_public_ip_on_launch = false

  tags = merge(local.tags, {
    Name                              = "${local.name}-private-${each.value}"
    "kubernetes.io/role/internal-elb" = "1"
    "karpenter.sh/discovery"          = local.name
  })
}

# EN-US: Routes public subnet traffic to the internet and tags subnets for load balancers.
# PT-BR: Encaminha o tráfego das sub-redes públicas para a internet e as identifica para load balancers.
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = merge(local.tags, { Name = "${local.name}-public-rt" })
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# EN-US: Provides outbound internet access from private EKS subnets through NAT.
# PT-BR: Fornece saída para a internet às sub-redes privadas do EKS por meio do NAT.
resource "aws_eip" "nat" {
  count  = var.single_nat_gateway ? 1 : length(local.availability_zones)
  domain = "vpc"

  tags = merge(local.tags, { Name = "${local.name}-nat-${count.index}" })
}

resource "aws_nat_gateway" "this" {
  count = var.single_nat_gateway ? 1 : length(local.availability_zones)

  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[var.single_nat_gateway ? "0" : tostring(count.index)].id

  depends_on = [aws_internet_gateway.this]
  tags       = merge(local.tags, { Name = "${local.name}-nat-${count.index}" })
}

resource "aws_route_table" "private" {
  count  = length(local.availability_zones)
  vpc_id = aws_vpc.this.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.this[var.single_nat_gateway ? 0 : count.index].id
  }

  tags = merge(local.tags, { Name = "${local.name}-private-rt-${count.index}" })
}

resource "aws_route_table_association" "private" {
  count = length(local.availability_zones)

  subnet_id      = aws_subnet.private[tostring(count.index)].id
  route_table_id = aws_route_table.private[count.index].id
}

# EN-US: Grants the EKS service its cluster role and provisions the control plane.
# PT-BR: Concede ao serviço EKS a função IAM do cluster e provisiona o control plane.
resource "aws_iam_role" "cluster" {
  name = "${local.name}-eks-cluster"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "eks.amazonaws.com" }
    }]
  })

  tags = local.tags
}

resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_eks_cluster" "this" {
  name     = local.name
  role_arn = aws_iam_role.cluster.arn
  version  = var.kubernetes_version

  vpc_config {
    subnet_ids              = values(aws_subnet.private)[*].id
    endpoint_private_access = true
    endpoint_public_access  = var.endpoint_public_access
    public_access_cidrs     = var.admin_cidrs
  }

  depends_on = [aws_iam_role_policy_attachment.cluster]
  tags       = local.tags
}

# EN-US: OIDC provider of the cluster for IRSA (IAM Roles for Service Accounts), used by the
# Karpenter and AWS Load Balancer Controller service accounts.
# PT-BR: Provider OIDC do cluster para IRSA (IAM Roles for Service Accounts), usado pelas
# service accounts do Karpenter e do AWS Load Balancer Controller.
data "tls_certificate" "oidc" {
  url = aws_eks_cluster.this.identity[0].oidc[0].issuer
}

resource "aws_iam_openid_connect_provider" "cluster" {
  url             = aws_eks_cluster.this.identity[0].oidc[0].issuer
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.oidc.certificates[0].sha1_fingerprint]
  tags            = local.tags
}

# EN-US: Issuer without the scheme, as used in the IRSA trust policy condition keys.
# PT-BR: Issuer sem o esquema, como usado nas chaves de condição da trust policy do IRSA.
locals {
  oidc_issuer = replace(aws_eks_cluster.this.identity[0].oidc[0].issuer, "https://", "")
}

# EN-US: Latest add-on version compatible with the cluster version. Without a pinned version the
# add-ons would stay on the release installed at creation time and fall behind on upgrades.
# PT-BR: Versão mais recente de cada add-on compatível com a versão do cluster. Sem uma versão
# definida, os add-ons ficariam na release instalada na criação e defasados nos upgrades.
data "aws_eks_addon_version" "this" {
  for_each = toset(["vpc-cni", "kube-proxy", "coredns"])

  addon_name         = each.value
  kubernetes_version = aws_eks_cluster.this.version
  most_recent        = true
}

# EN-US: Installs core EKS networking and proxy add-ons before the nodes, so they become Ready.
# PT-BR: Instala os add-ons de rede e proxy do EKS antes dos nodes, para que fiquem Ready.
resource "aws_eks_addon" "vpc_cni" {
  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = "vpc-cni"
  addon_version               = data.aws_eks_addon_version.this["vpc-cni"].version
  resolve_conflicts_on_update = "PRESERVE"
  tags                        = local.tags
}

resource "aws_eks_addon" "kube_proxy" {
  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = "kube-proxy"
  addon_version               = data.aws_eks_addon_version.this["kube-proxy"].version
  resolve_conflicts_on_update = "PRESERVE"
  tags                        = local.tags
}

# EN-US: CoreDNS runs as a Deployment, so it needs nodes to schedule its pods and become ACTIVE.
# PT-BR: O CoreDNS roda como Deployment e precisa de nodes para agendar seus pods e ficar ACTIVE.
resource "aws_eks_addon" "coredns" {
  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = "coredns"
  addon_version               = data.aws_eks_addon_version.this["coredns"].version
  resolve_conflicts_on_update = "PRESERVE"
  tags                        = local.tags

  depends_on = [aws_eks_node_group.this]
}

# EN-US: Grants EC2 worker nodes the IAM permissions required to join and operate.
# PT-BR: Concede aos workers EC2 as permissões IAM necessárias para ingressar e operar.
resource "aws_iam_role" "nodes" {
  name = "${local.name}-eks-nodes"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })

  tags = local.tags
}

resource "aws_iam_role_policy_attachment" "nodes" {
  for_each = toset([
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
  ])

  role       = aws_iam_role.nodes.name
  policy_arn = each.value
}

# EN-US: Creates the managed worker group in private subnets with configurable scaling.
# PT-BR: Cria o grupo gerenciado de workers em sub-redes privadas com escala configurável.
resource "aws_eks_node_group" "this" {
  cluster_name           = aws_eks_cluster.this.name
  node_group_name_prefix = "${local.name}-nodes-"
  node_role_arn          = aws_iam_role.nodes.arn
  subnet_ids             = values(aws_subnet.private)[*].id
  instance_types         = var.node_instance_types

  # EN-US: Amazon Linux 2023, the default AMI for new node groups since Kubernetes 1.30 (Amazon
  # Linux 2 AMIs end with 1.32). Changing the AMI type replaces the node group.
  # PT-BR: Amazon Linux 2023, a AMI padrão para novos node groups desde o Kubernetes 1.30 (as
  # AMIs Amazon Linux 2 terminam na 1.32). Trocar o tipo de AMI recria o node group.
  ami_type = "AL2023_x86_64_STANDARD"

  # EN-US: Follows the control plane version, so an upgrade also rolls the managed nodes
  # (after the cluster itself is upgraded).
  # PT-BR: Acompanha a versão do control plane, para o upgrade também atualizar os nodes
  # gerenciados (depois que o próprio cluster for atualizado).
  version = aws_eks_cluster.this.version

  scaling_config {
    desired_size = var.node_desired_size
    min_size     = var.node_min_size
    max_size     = var.node_max_size
  }

  depends_on = [
    aws_iam_role_policy_attachment.nodes,
    aws_eks_addon.vpc_cni,
    aws_eks_addon.kube_proxy,
  ]

  # EN-US: The new node group (name with a random suffix) comes up before the old one is
  # removed, so the cluster is never left without the base nodes that run Karpenter and CoreDNS.
  # PT-BR: O node group novo (nome com sufixo aleatório) sobe antes de o antigo ser removido,
  # para o cluster nunca ficar sem os nodes base que rodam o Karpenter e o CoreDNS.
  lifecycle {
    create_before_destroy = true
  }

  tags = local.tags
}
