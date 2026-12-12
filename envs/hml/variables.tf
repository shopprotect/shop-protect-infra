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
