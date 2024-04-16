# EN-US: AWS-side resources required by Karpenter v0.32: discovery tags, node and controller IAM
# (controller through IRSA) and the interruption queue. The Helm chart, the NodePool/EC2NodeClass
# manifests and the aws-auth entry for the node role are applied separately against the
# Kubernetes API.
# PT-BR: Recursos AWS exigidos pelo Karpenter v0.32: tags de descoberta, IAM dos nodes e do
# controller (o controller via IRSA) e fila de interrupções. O chart Helm, os manifestos
# NodePool/EC2NodeClass e a entrada da role dos nodes no aws-auth são aplicados separadamente
# na API do Kubernetes.
locals {
  karpenter_namespace       = "kube-system"
  karpenter_service_account = "karpenter"
  # EN-US: arn:<partition>:eks:<region>:<account>:cluster/<name>
  # PT-BR: arn:<partição>:eks:<região>:<conta>:cluster/<nome>
  partition       = split(":", aws_eks_cluster.this.arn)[1]
  region          = split(":", aws_eks_cluster.this.arn)[3]
  account_id      = split(":", aws_eks_cluster.this.arn)[4]
  cluster_tag_key = "kubernetes.io/cluster/${local.name}"
}

# EN-US: Tags the EKS-managed cluster security group so EC2NodeClass can discover it.
# PT-BR: Etiqueta o security group gerenciado pelo EKS para descoberta pelo EC2NodeClass.
resource "aws_ec2_tag" "karpenter_cluster_sg" {
  resource_id = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
  key         = "karpenter.sh/discovery"
  value       = local.name
}

# EN-US: IAM role used by EC2 instances that Karpenter launches. Karpenter creates the instance
# profile from it; the role is mapped in aws-auth (output aws_auth_config_map) so nodes can join.
# PT-BR: Role IAM das instâncias EC2 criadas pelo Karpenter. O Karpenter cria o instance profile
# a partir dela; a role é mapeada no aws-auth (saída aws_auth_config_map) para os nodes entrarem.
resource "aws_iam_role" "karpenter_node" {
  name = "${local.name}-karpenter-node"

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

resource "aws_iam_role_policy_attachment" "karpenter_node" {
  for_each = toset([
    "AmazonEKSWorkerNodePolicy",
    "AmazonEKS_CNI_Policy",
    "AmazonEC2ContainerRegistryReadOnly",
    "AmazonSSMManagedInstanceCore",
  ])

  role       = aws_iam_role.karpenter_node.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/${each.value}"
}

# EN-US: SQS queue fed by EventBridge with spot interruptions, rebalance, health and state events.
# PT-BR: Fila SQS alimentada pelo EventBridge com interrupções spot, rebalance, health e estado.
resource "aws_sqs_queue" "karpenter" {
  name                      = local.name
  message_retention_seconds = 300
  sqs_managed_sse_enabled   = true
  tags                      = local.tags
}

data "aws_iam_policy_document" "karpenter_queue" {
  statement {
    sid       = "AllowEventBridge"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.karpenter.arn]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com", "sqs.amazonaws.com"]
    }
  }

  statement {
    sid       = "DenyHTTP"
    effect    = "Deny"
    actions   = ["sqs:*"]
    resources = [aws_sqs_queue.karpenter.arn]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_sqs_queue_policy" "karpenter" {
  queue_url = aws_sqs_queue.karpenter.url
  policy    = data.aws_iam_policy_document.karpenter_queue.json
}

locals {
  karpenter_events = {
    health    = { source = "aws.health", detail_type = "AWS Health Event" }
    spot      = { source = "aws.ec2", detail_type = "EC2 Spot Instance Interruption Warning" }
    rebalance = { source = "aws.ec2", detail_type = "EC2 Instance Rebalance Recommendation" }
    state     = { source = "aws.ec2", detail_type = "EC2 Instance State-change Notification" }
  }
}

resource "aws_cloudwatch_event_rule" "karpenter" {
  for_each = local.karpenter_events

  name = "${local.name}-karpenter-${each.key}"
  event_pattern = jsonencode({
    source        = [each.value.source]
    "detail-type" = [each.value.detail_type]
  })

  tags = local.tags
}

resource "aws_cloudwatch_event_target" "karpenter" {
  for_each = local.karpenter_events

  rule = aws_cloudwatch_event_rule.karpenter[each.key].name
  arn  = aws_sqs_queue.karpenter.arn
}


# EN-US: Controller policy scoped to this cluster. The template is the KarpenterControllerPolicy of
# the official CloudFormation template for the Karpenter version in use; replace it on upgrades.
# PT-BR: Policy do controller restrita a este cluster. O template é a KarpenterControllerPolicy do
# CloudFormation oficial da versão do Karpenter em uso; substitua-o nos upgrades.
locals {
  karpenter_controller_policy = templatefile("${path.module}/policies/karpenter-controller.json.tftpl", {
    partition     = local.partition
    region        = local.region
    account_id    = local.account_id
    cluster_name  = local.name
    queue_arn     = aws_sqs_queue.karpenter.arn
    node_role_arn = aws_iam_role.karpenter_node.arn
  })
}

# EN-US: Controller IAM role assumed through IRSA by the kube-system/karpenter service account.
# PT-BR: Role IAM do controller assumida via IRSA pela service account kube-system/karpenter.
resource "aws_iam_role" "karpenter_controller" {
  name               = "${local.name}-karpenter-controller"
  assume_role_policy = data.aws_iam_policy_document.karpenter_controller_assume.json
  tags               = local.tags
}

data "aws_iam_policy_document" "karpenter_controller_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.cluster.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer}:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer}:sub"
      values   = ["system:serviceaccount:${local.karpenter_namespace}:${local.karpenter_service_account}"]
    }
  }
}

resource "aws_iam_role_policy" "karpenter_controller" {
  name   = "karpenter-controller"
  role   = aws_iam_role.karpenter_controller.id
  policy = local.karpenter_controller_policy
}
