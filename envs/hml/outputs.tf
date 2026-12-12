output "alb_dns_name" {
  description = "Crie na GoDaddy: CNAME hml -> este valor."
  value       = aws_lb.main.dns_name
}

output "acm_validation_records" {
  description = "Crie na GoDaddy estes CNAMEs para validar o certificado. Depois, certificate_validated = true."
  value = [for o in aws_acm_certificate.hml.domain_validation_options : {
    name  = o.resource_record_name
    type  = o.resource_record_type
    value = o.resource_record_value
  }]
}

output "ecr_repositories" {
  value = { for k, r in aws_ecr_repository.app : k => r.repository_url }
}

output "deploy_role_arns" {
  description = "Vão como variável AWS_DEPLOY_ROLE_ARN nos repositórios da API e do front."
  value       = { for k, r in aws_iam_role.deploy : k => r.arn }
}

output "mitsui_secret_name" {
  value = aws_secretsmanager_secret.mitsui.name
}
