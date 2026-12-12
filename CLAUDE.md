# Shop Protect Infra

Terraform da AWS do Shop Protect. Hoje há um ambiente: homologação (`envs/hml`), conta 237553821180, região **us-east-2**.

## Restrições da conta (não tente contornar)

- A conta está numa AWS Organization cuja SCP só libera **us-east-2**. Nada em us-east-1 ou sa-east-1: CloudFront e certificados ACM globais não funcionam.
- Conta no plano gratuito (US$ 100 de crédito). Todo recurso novo precisa de estimativa de custo na descrição do PR. Orçamento com alerta: US$ 80/mês.
- Sem NAT Gateway (ADR 008 em shop-protect-api).

## Como muda

- Toda mudança entra por PR. O workflow `terraform` roda `plan` no PR (papel só leitura) e comenta o resultado; o merge na `main` roda `apply`.
- Ninguém roda `apply` local. Agentes não têm credencial AWS.
- `bootstrap/aws-bootstrap.sh` cria o que o Terraform precisa para existir (OIDC, papéis de plan/apply, bucket de estado, orçamento). Roda uma vez, à mão, no CloudShell.

## Regras

1. Segredos nunca no Terraform nem no Git. O Terraform cria o segredo vazio; o valor é preenchido no console.
2. Papéis de deploy só confiam na `main` do repositório correspondente.
3. `terraform fmt` e `terraform validate` precisam passar.
4. Mudança que destrói o RDS ou a VPC exige aprovação explícita do dono no PR.

## Validar localmente

```bash
cd envs/hml
terraform fmt -check -recursive
terraform init -backend=false && terraform validate
```
