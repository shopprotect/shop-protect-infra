resource "aws_ecs_cluster" "main" {
  name = local.name
}

resource "aws_cloudwatch_log_group" "app" {
  for_each          = toset(["api", "web"])
  name              = "/shop-protect/hml/${each.key}"
  retention_in_days = 14
}

# Credenciais da Mitsui: o valor é preenchido à mão no console (nunca pelo Terraform nem pelo Git).
# Formato: {"SubscriptionKey":"","Username":"","Password":"","ClientKey":"","ClientCode":""}
resource "aws_secretsmanager_secret" "mitsui" {
  name                    = "shop-protect/hml/mitsui"
  description             = "Credenciais de homologação da API Mitsui"
  recovery_window_in_days = 0
}

data "aws_iam_policy_document" "ecs_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "execution" {
  name               = "${local.name}-ecs-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Papel da aplicação em execução. Lê em tempo de execução o segredo da Mitsui e o do banco.
# O RDS troca a senha do banco a cada 7 dias; por isso a API busca a senha no Secrets Manager
# periodicamente, em vez de recebê-la uma vez na subida da tarefa.
resource "aws_iam_role" "api_task" {
  name               = "${local.name}-api-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

data "aws_iam_policy_document" "api_task" {
  statement {
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      aws_secretsmanager_secret.mitsui.arn,
      aws_db_instance.main.master_user_secret[0].secret_arn,
    ]
  }
}

resource "aws_iam_role_policy" "api_task" {
  name   = "app"
  role   = aws_iam_role.api_task.id
  policy = data.aws_iam_policy_document.api_task.json
}

resource "aws_ecs_task_definition" "api" {
  family                   = "${local.name}-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.api_task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name         = "api"
    image        = "${aws_ecr_repository.app["api"].repository_url}:main"
    essential    = true
    portMappings = [{ containerPort = local.container_port, protocol = "tcp" }]
    environment = [
      { name = "ASPNETCORE_ENVIRONMENT", value = "Homologation" },
      { name = "Database__Host", value = aws_db_instance.main.address },
      { name = "Database__Name", value = aws_db_instance.main.db_name },
      { name = "Database__Username", value = aws_db_instance.main.username },
      { name = "Database__SecretId", value = aws_db_instance.main.master_user_secret[0].secret_arn },
      { name = "Mitsui__SecretId", value = aws_secretsmanager_secret.mitsui.name },
      # Loja do perfil provisório "lojista" até o cadastro de lojas (fatia 3). CNPJ GERADO (dígitos válidos, não existe na
      # Receita): serve para o simulador. Na homologação real da Mitsui, trocar por um CNPJ ativo.
      { name = "Quoting__Stores__8e7f0a33-41c2-4d55-b1a9-2c3d4e5f6a02__Cnpj", value = "11.222.333/0001-81" },
      { name = "Quoting__Stores__8e7f0a33-41c2-4d55-b1a9-2c3d4e5f6a02__LegalName", value = "Café Aurora Ltda" },
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.app["api"].name
        awslogs-region        = var.region
        awslogs-stream-prefix = "api"
      }
    }
  }])
}

resource "aws_ecs_task_definition" "web" {
  family                   = "${local.name}-web"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name         = "web"
    image        = "${aws_ecr_repository.app["web"].repository_url}:main"
    essential    = true
    portMappings = [{ containerPort = local.container_port, protocol = "tcp" }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.app["web"].name
        awslogs-region        = var.region
        awslogs-stream-prefix = "web"
      }
    }
  }])
}

locals {
  services = {
    api = { task = aws_ecs_task_definition.api.arn, tg = aws_lb_target_group.api.arn, count = var.api_desired_count }
    web = { task = aws_ecs_task_definition.web.arn, tg = aws_lb_target_group.web.arn, count = var.web_desired_count }
  }
}

resource "aws_ecs_service" "app" {
  for_each        = local.services
  name            = each.key
  cluster         = aws_ecs_cluster.main.id
  task_definition = each.value.task
  desired_count   = each.value.count
  launch_type     = "FARGATE"

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = aws_subnet.public[*].id
    security_groups  = [aws_security_group.tasks.id]
    assign_public_ip = true # sem NAT (ADR 008)
  }

  load_balancer {
    target_group_arn = each.value.tg
    container_name   = each.key
    container_port   = local.container_port
  }

  depends_on = [aws_lb_listener.http, aws_lb_listener_rule.api]

  # Quem troca a revisão em uso é o pipeline de deploy de cada repositório (imagem com a tag do commit).
  # O Terraform só mantém o modelo (variáveis, segredos, recursos); uma mudança nele entra no ar no próximo deploy.
  lifecycle {
    ignore_changes = [task_definition]
  }
}
