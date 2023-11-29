# EN-US: Looks up AWS availability zones, Ubuntu AMI and account/region metadata.
# PT-BR: Consulta zonas de disponibilidade, AMI Ubuntu e metadados da conta/região AWS.
data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_ssm_parameter" "ubuntu_ami" {
  name = "/aws/service/canonical/ubuntu/server/22.04/stable/current/amd64/hvm/ebs-gp2/ami-id"
}

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}
data "aws_partition" "current" {}

# EN-US: Builds shared cluster names, selected zones, tags and the join-token parameter path.
# PT-BR: Monta nomes compartilhados, zonas selecionadas, tags e o caminho do parâmetro do token de junção.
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
  join_parameter_name = "/${local.name}/kubeadm/join-command"
}

# EN-US: Creates the cluster VPC, public subnets and internet routing.
# PT-BR: Cria a VPC do cluster, as sub-redes públicas e o roteamento para a internet.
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
    Name = "${local.name}-public-${each.value}"
  })
}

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

# EN-US: Allows only administrator CIDRs to reach the API; node traffic stays inside this group.
# PT-BR: Permite acesso à API somente pelos CIDRs administrativos; o tráfego entre nós fica restrito a este grupo.
resource "aws_security_group" "cluster" {
  name        = "${local.name}-cluster"
  description = "Kubernetes API and node traffic"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "Kubernetes API from administrators"
    protocol    = "tcp"
    from_port   = 6443
    to_port     = 6443
    cidr_blocks = var.admin_cidrs
  }

  ingress {
    description = "Node-to-node and control-plane traffic"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    self        = true
  }

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.tags, { Name = "${local.name}-cluster-sg" })
}

# EN-US: Gives instances SSM administration and narrowly scoped access to the join parameter.
# PT-BR: Habilita administração das instâncias via SSM e acesso restrito ao parâmetro de junção.
resource "aws_iam_role" "instances" {
  name = "${local.name}-instances"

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

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.instances.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "join_parameter" {
  name = "${local.name}-join-parameter"
  role = aws_iam_role.instances.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ssm:GetParameter",
        "ssm:PutParameter",
      ]
      Resource = "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:parameter${local.join_parameter_name}"
    }]
  })
}

resource "aws_iam_instance_profile" "this" {
  name = "${local.name}-instances"
  role = aws_iam_role.instances.name
  tags = local.tags
}

# EN-US: Reserves a stable public address and bootstraps the single kubeadm control plane.
# PT-BR: Reserva um endereço público estável e inicializa o único control plane kubeadm.
resource "aws_eip" "control_plane" {
  domain = "vpc"
  tags   = merge(local.tags, { Name = "${local.name}-control-plane-eip" })
}

resource "aws_instance" "control_plane" {
  ami                         = data.aws_ssm_parameter.ubuntu_ami.value
  instance_type               = var.control_plane_instance_type
  subnet_id                   = aws_subnet.public["0"].id
  vpc_security_group_ids      = [aws_security_group.cluster.id]
  iam_instance_profile        = aws_iam_instance_profile.this.name
  associate_public_ip_address = true

  user_data_base64 = base64encode(templatefile("${path.module}/control-plane.sh.tftpl", {
    kubernetes_version = var.kubernetes_version
    join_parameter     = local.join_parameter_name
    region             = data.aws_region.current.name
    api_endpoint       = aws_eip.control_plane.public_ip
  }))

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  depends_on = [
    aws_iam_role_policy_attachment.ssm,
    aws_iam_role_policy.join_parameter,
    aws_route_table_association.public,
  ]

  tags = merge(local.tags, { Name = "${local.name}-control-plane" })
}

resource "aws_eip_association" "control_plane" {
  instance_id   = aws_instance.control_plane.id
  allocation_id = aws_eip.control_plane.id
}

# EN-US: Defines worker instance configuration and bootstraps each worker into the cluster.
# PT-BR: Define a configuração das instâncias worker e inicializa cada worker no cluster.
resource "aws_launch_template" "workers" {
  name_prefix   = "${local.name}-worker-"
  image_id      = data.aws_ssm_parameter.ubuntu_ami.value
  instance_type = var.worker_instance_type

  vpc_security_group_ids = [aws_security_group.cluster.id]

  iam_instance_profile {
    name = aws_iam_instance_profile.this.name
  }

  user_data = base64encode(templatefile("${path.module}/worker.sh.tftpl", {
    kubernetes_version = var.kubernetes_version
    join_parameter     = local.join_parameter_name
    region             = data.aws_region.current.name
  }))

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  block_device_mappings {
    device_name = "/dev/sda1"
    ebs {
      volume_size           = 30
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags          = merge(local.tags, { Name = "${local.name}-worker" })
  }

  depends_on = [
    aws_iam_role_policy_attachment.ssm,
    aws_iam_role_policy.join_parameter,
  ]
}

# EN-US: Maintains the configured worker capacity across the selected public subnets.
# PT-BR: Mantém a capacidade configurada de workers entre as sub-redes públicas selecionadas.
resource "aws_autoscaling_group" "workers" {
  name                = "${local.name}-workers"
  min_size            = var.worker_min_size
  max_size            = var.worker_max_size
  desired_capacity    = var.worker_desired_size
  vpc_zone_identifier = [for key in sort(keys(aws_subnet.public)) : aws_subnet.public[key].id]

  launch_template {
    id      = aws_launch_template.workers.id
    version = aws_launch_template.workers.latest_version
  }

  depends_on = [
    aws_instance.control_plane,
    aws_eip_association.control_plane,
    aws_route_table_association.public,
  ]

  tag {
    key                 = "Name"
    value               = "${local.name}-worker"
    propagate_at_launch = true
  }

  tag {
    key                 = "Environment"
    value               = var.environment
    propagate_at_launch = true
  }
}
