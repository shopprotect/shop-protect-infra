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

## Deploy das aplicações

O Terraform cria a task definition como modelo, mas quem coloca uma revisão no ar é o pipeline da API e do web:
ele registra uma revisão nova com a imagem do commit (`:<sha>`) e espera o serviço estabilizar. Por isso o serviço
ECS ignora `task_definition` no Terraform. Mudou variável ou segredo aqui? Entra no ar no próximo deploy
(ou rode o `pipeline` do repositório à mão, pelo `workflow_dispatch`).
Na API, antes de atualizar o serviço, o pipeline roda a migração do banco numa tarefa avulsa com a mesma revisão
(`--migrate`). Se a migração falhar, o deploy para e a versão no ar continua a anterior.
