# EN-US: IAM for the AWS Load Balancer Controller, which turns Ingress/Service objects into
# ALBs/NLBs. The policy file is the upstream iam_policy.json of the controller release in use
# (v2.6.2); refresh it when upgrading the chart. The Helm chart itself is installed separately.
# PT-BR: IAM do AWS Load Balancer Controller, que transforma objetos Ingress/Service em
# ALBs/NLBs. O arquivo de policy é o iam_policy.json oficial da versão do controller em uso
# (v2.6.2); atualize-o ao subir a versão do chart. O chart Helm é instalado separadamente.
locals {
  lbc_service_account = "aws-load-balancer-controller"
}

# EN-US: Only the kube-system/aws-load-balancer-controller service account can assume the role (IRSA).
# PT-BR: Só a service account kube-system/aws-load-balancer-controller pode assumir a role (IRSA).
data "aws_iam_policy_document" "load_balancer_controller_assume" {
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
      values   = ["system:serviceaccount:kube-system:${local.lbc_service_account}"]
    }
  }
}

resource "aws_iam_role" "load_balancer_controller" {
  name               = "${local.name}-aws-load-balancer-controller"
  assume_role_policy = data.aws_iam_policy_document.load_balancer_controller_assume.json
  tags               = local.tags
}

resource "aws_iam_role_policy" "load_balancer_controller" {
  name   = "aws-load-balancer-controller"
  role   = aws_iam_role.load_balancer_controller.id
  policy = file("${path.module}/policies/aws-load-balancer-controller.json")
}
