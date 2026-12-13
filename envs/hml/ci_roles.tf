# Papéis que os repositórios da API e do front assumem (OIDC) para publicar imagem e atualizar o serviço.
# O provedor OIDC foi criado pelo bootstrap.
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

data "aws_iam_policy_document" "deploy_assume" {
  for_each = toset(["api", "web"])

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    # Só a main publica em homologação.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_owner}@${var.github_owner_id}/shop-protect-${each.key}@${var.github_repo_ids[each.key]}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "deploy" {
  for_each           = toset(["api", "web"])
  name               = "shop-protect-gha-deploy-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.deploy_assume[each.key].json
}

data "aws_iam_policy_document" "deploy" {
  for_each = toset(["api", "web"])

  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:CompleteLayerUpload",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = [aws_ecr_repository.app[each.key].arn]
  }
  statement {
    actions   = ["ecs:UpdateService", "ecs:DescribeServices"]
    resources = [aws_ecs_service.app[each.key].id]
  }
  # O deploy registra uma revisão nova da task definition apontando para a imagem do commit (tag imutável),
  # para o rollback do circuit breaker voltar de fato para a imagem anterior. Estas duas ações não aceitam
  # restrição por recurso na AWS.
  statement {
    actions   = ["ecs:DescribeTaskDefinition", "ecs:RegisterTaskDefinition"]
    resources = ["*"]
  }
  statement {
    actions   = ["iam:PassRole"]
    resources = compact([aws_iam_role.execution.arn, each.key == "api" ? aws_iam_role.api_task.arn : ""])
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "deploy" {
  for_each = toset(["api", "web"])
  name     = "deploy"
  role     = aws_iam_role.deploy[each.key].id
  policy   = data.aws_iam_policy_document.deploy[each.key].json
}

data "aws_caller_identity" "current" {}

# Migração do banco: o pipeline da API roda, antes do deploy, uma tarefa avulsa com a imagem nova
# ("dotnet ShopProtect.Api.dll --migrate"), espera terminar e lê o log se falhar.
data "aws_iam_policy_document" "deploy_api_migration" {
  statement {
    actions   = ["ecs:RunTask"]
    resources = ["arn:aws:ecs:${var.region}:${data.aws_caller_identity.current.account_id}:task-definition/${aws_ecs_task_definition.api.family}:*"]
    condition {
      test     = "ArnEquals"
      variable = "ecs:cluster"
      values   = [aws_ecs_cluster.main.arn]
    }
  }
  statement {
    actions   = ["ecs:DescribeTasks"]
    resources = ["arn:aws:ecs:${var.region}:${data.aws_caller_identity.current.account_id}:task/${aws_ecs_cluster.main.name}/*"]
  }
  statement {
    actions   = ["logs:GetLogEvents"]
    resources = ["${aws_cloudwatch_log_group.app["api"].arn}:log-stream:*"]
  }
}

resource "aws_iam_role_policy" "deploy_api_migration" {
  name   = "migration"
  role   = aws_iam_role.deploy["api"].id
  policy = data.aws_iam_policy_document.deploy_api_migration.json
}
