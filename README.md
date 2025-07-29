# AWS Kubernetes Terraform modules

Este projeto contém dois módulos Terraform independentes:

- `modules/eks`: cluster gerenciado pelo Amazon EKS, com nodes em sub-redes privadas.
- `modules/kubeadm`: cluster Kubernetes autogerenciado via kubeadm em instâncias EC2.

Cada módulo cria sua própria VPC. Para restringir o acesso público à API, informe
`admin_cidrs` com os CIDRs de saída dos administradores (por exemplo,
`["203.0.113.10/32"]`). `environment` é uma variável obrigatória e é usada na
nomenclatura e nas tags; tamanho e disponibilidade são configurados por variáveis
separadas.

## Requisitos

- Terraform >= 1.6
- Credenciais AWS com permissões para criar VPC, EC2, IAM e os recursos do cluster
- Região AWS com pelo menos duas zonas de disponibilidade

## Exemplos

Os diretórios `examples/eks` e `examples/kubeadm` são raízes Terraform independentes.
Em cada um, copie `terraform.tfvars.example` para `terraform.tfvars`, ajuste região,
ambiente e `admin_cidrs` (troque o CIDR de exemplo pelo seu IP/rede de saída), e
execute:

```sh
terraform init
terraform plan
terraform apply
```

Execute os comandos dentro do diretório do exemplo escolhido. Os exemplos usam
valores de capacidade iniciais; ajuste-os por variáveis conforme o ambiente.
No EKS, configure o kubeconfig com `aws eks update-kubeconfig --region <região>
--name <cluster_name>`. No kubeadm, acesse o control plane por Session Manager e
consulte `/etc/kubernetes/admin.conf` para configurar um cliente Kubernetes
administrativo.

## Autoscaling de nodes no EKS com Karpenter

O módulo `modules/eks` cria a parte AWS do [Karpenter](https://karpenter.sh) v0.32: a role
IAM do controller (via IRSA, com o provider OIDC do cluster), a role dos nodes, a fila SQS
de interrupções com as regras do EventBridge e a tag `karpenter.sh/discovery` nas sub-redes
privadas e no security group do cluster. O managed node group continua
existindo como base fixa e roda o próprio Karpenter e o CoreDNS. Os nodes extras são
criados e removidos pelo Karpenter conforme houver pods pendentes.

Depois do `terraform apply`, a partir de uma máquina com acesso à API do cluster:

```sh
aws eks update-kubeconfig --region <região> --name "$(terraform output -raw cluster_name)"
terraform output -raw aws_auth_config_map | kubectl apply -f -
eval "$(terraform output -raw karpenter_helm_command)"
terraform output -raw karpenter_manifests | kubectl apply -f -
```

O `aws_auth_config_map` registra a role dos nodes do Karpenter no ConfigMap `aws-auth`, sem o
qual esses nodes não conseguem entrar no cluster. Ele já inclui a role do managed node group.
Os manifestos usam as APIs `v1` (`NodePool` e `EC2NodeClass`) estáveis desde o Karpenter 1.0, e o
próprio Karpenter cria o instance profile a partir da role dos nodes.

A versão do chart (`karpenter_version`) precisa ser compatível com
`kubernetes_version` (consulte https://karpenter.sh/docs/upgrading/compatibility).
`karpenter_cpu_limit` limita o total de vCPUs que o Karpenter pode criar.
Para usar spot, defina `karpenter_capacity_types = ["on-demand", "spot"]`; a
conta precisa ter a service-linked role `AWSServiceRoleForEC2Spot`.

Antes de destruir o cluster, apague o NodePool (`kubectl delete nodepool default`)
para que o Karpenter encerre as instâncias que criou, pois elas não fazem parte do
estado do Terraform.

### Upgrade de versão do Kubernetes

Suba `kubernetes_version` uma versão minor por vez (por exemplo, de 1.32 para 1.33) e rode
`terraform apply`. O EKS atualiza primeiro o control plane e, em seguida, o managed node group,
que acompanha a versão do cluster. Os add-ons `vpc-cni`, `kube-proxy` e `coredns` também sobem
para a versão mais recente compatível com a nova versão do Kubernetes. Os nodes do Karpenter são trocados pelo drift: a AMI
`AL2023` passa a apontar para a nova versão e o Karpenter substitui os nodes antigos aos poucos,
respeitando os PodDisruptionBudgets. Antes de subir, confira se a versão do Karpenter, do AWS
Load Balancer Controller e do Traefik suportam a nova versão. Ao subir o Karpenter, siga o
[guia de upgrade](https://karpenter.sh/docs/upgrading/upgrade-guide/) da versão de destino e
troque `modules/eks/policies/karpenter-controller.json.tftpl` pela `KarpenterControllerPolicy`
do CloudFormation oficial dessa versão.

Os CRDs do Karpenter vêm do chart `karpenter-crd`, porque o Helm não atualiza CRDs de um chart
já instalado. Num cluster em que eles foram criados pelo chart `karpenter`, marque-os uma vez
para o `karpenter-crd` poder assumi-los:

```sh
for crd in nodepools.karpenter.sh nodeclaims.karpenter.sh ec2nodeclasses.karpenter.k8s.aws; do
  kubectl label crd "$crd" app.kubernetes.io/managed-by=Helm --overwrite
  kubectl annotate crd "$crd" meta.helm.sh/release-name=karpenter-crd meta.helm.sh/release-namespace=kube-system --overwrite
done
```

#### Migração do Karpenter 0.37 para 1.0 (APIs v1)

A 1.0 troca as APIs `v1beta1` pelas `v1` e só suporta o Kubernetes 1.31 a partir dela, então
migre o Karpenter antes de subir o cluster para a 1.31. Resumo do
[guia de migração](https://karpenter.sh/v1.0/upgrading/v1-migration/):

1. Rode o `karpenter_helm_command` com `karpenter_version = "0.37.6"`, o último patch da 0.37,
   que traz os conversion webhooks entre `v1beta1` e `v1` e permite voltar da 1.0 se preciso.
2. Com `kubernetes_version = "1.30"`, rode `terraform apply` para aplicar a nova policy do
   controller (ela restringe instâncias e instance profiles pela tag `eks:eks-cluster-name`).
3. Rode o `karpenter_helm_command` com `karpenter_version = "1.0.8"`. O `karpenter-crd` instala
   os CRDs `v1` com os conversion webhooks e o Karpenter converte os recursos existentes.
4. Aplique os manifestos `v1` (`terraform output -raw karpenter_manifests | kubectl apply -f -`).
   Na `v1`, o `expireAfter` foi para `spec.template.spec` e o `WhenUnderutilized` virou
   `WhenEmptyOrUnderutilized`.
5. Só então suba `kubernetes_version` para a 1.31.

A 1.1 deixa de servir as APIs `v1beta1` e remove os conversion webhooks, então todos os
recursos do Karpenter precisam estar gravados em `v1` antes de passar da 1.0. O passo 4 regrava
o `NodePool` e o `EC2NodeClass`; as `NodeClaims` são regravadas pelo próprio Karpenter. Depois
disso, siga da 1.0 direto para a versão de destino (por exemplo, a 1.6 para o Kubernetes 1.33),
revisando no [guia de upgrade](https://karpenter.sh/docs/upgrading/upgrade-guide/) as mudanças de
cada versão no caminho, e só então suba `kubernetes_version`.

## Entrada de tráfego no EKS: ALB + Traefik

O tráfego externo entra por um único ALB, criado pelo AWS Load Balancer Controller, que
encaminha tudo direto para os IPs dos pods do Traefik (`target-type: ip`). O Traefik v2.10
roteia para as aplicações por `Ingress` comum, já que ele é o IngressClass padrão, ou por
`IngressRoute`. O módulo cria a role IAM do controller via IRSA, e a policy em
`modules/eks/policies/` é a oficial da versão do controller em uso.

Depois do `terraform apply`, a partir de uma máquina com acesso à API do cluster:

```sh
eval "$(terraform output -raw ingress_install_commands)"
terraform output -raw ingress_manifests | kubectl apply -f -
kubectl apply -f ingress/whoami.yaml   # aplicação de demonstração em /whoami
curl "http://$(kubectl -n traefik get ingress traefik -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')/whoami"
```

O ALB só aceita os CIDRs de `alb_allowed_cidrs`, ou os de `admin_cidrs` se a lista estiver
vazia. Para publicar uma aplicação, crie um `Ingress` (o Traefik é o IngressClass padrão),
como em `ingress/whoami.yaml`.
O Traefik confia nos headers `X-Forwarded-*` vindos da VPC, então as aplicações recebem o IP
real do cliente como primeiro valor de `X-Forwarded-For`.

O dashboard do Traefik não é publicado pelo ALB: ele só responde no entrypoint interno
`traefik` (porta 9000). Para abrir:

```sh
kubectl -n traefik port-forward deploy/traefik 9000:9000
# http://localhost:9000/dashboard/
```

Antes de destruir o cluster, apague o Ingress (`kubectl -n traefik delete ingress traefik`).
O ALB e seus security groups são criados pelo controller, não fazem parte do estado do
Terraform e impediriam a remoção da VPC.

## Considerações operacionais

O módulo kubeadm cria um único control plane, portanto não oferece alta
disponibilidade do plano de controle. O bootstrap usa Calico e um token de junção
temporário guardado no Systems Manager Parameter Store. A API fica acessível pelo
Elastic IP do control plane, limitada a `admin_cidrs`; nodes não têm SSH aberto.
Use AWS Systems Manager Session Manager para administração das instâncias.

Ambos os módulos podem incorrer em custos AWS. Em particular, EKS, NAT Gateway,
Elastic IP, EC2, volumes EBS e transferência de dados são cobrados. A configuração
`single_nat_gateway` do EKS economiza em ambientes menores, mas reduz a resiliência
de saída entre zonas. Planeje backups, upgrades, monitoramento e acesso antes de
usar em produção.
