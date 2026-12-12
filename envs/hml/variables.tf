variable "account_id" {
  type    = string
  default = "237553821180"
}

variable "region" {
  type    = string
  default = "us-east-2"
}

variable "github_owner" {
  type    = string
  default = "shopprotect"
}

# O GitHub passou a emitir o "sub" do token OIDC com IDs imutáveis:
#   repo:<owner>@<owner_id>/<repo>@<repo_id>:ref:refs/heads/main
# Os IDs impedem que um repositório recriado com o mesmo nome herde o acesso.
variable "github_owner_id" {
  type    = string
  default = "368313140"
}

variable "github_repo_ids" {
  type = map(string)
  default = {
    api   = "1494268171"
    web   = "1494268352"
    infra = "1494268491"
  }
}

variable "domain" {
  description = "Domínio da homologação. O DNS fica na GoDaddy; os registros são criados à mão (ver outputs)."
  type        = string
  default     = "hml.shopprotect.com.br"
}

variable "certificate_validated" {
  description = <<-EOT
    Passe a true depois que o CNAME de validação do ACM (output acm_validation_records) estiver na GoDaddy
    e o certificado aparecer como "Issued". Antes disso o ALB atende só em HTTP.
  EOT
  type        = bool
  default     = false
}

variable "api_desired_count" {
  description = "0 até a primeira imagem da API estar no ECR."
  type        = number
  default     = 0
}

variable "web_desired_count" {
  description = "0 até a primeira imagem do front estar no ECR."
  type        = number
  default     = 0
}
