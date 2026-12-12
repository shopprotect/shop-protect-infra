# shop-protect-infra

Infraestrutura da plataforma Shop Protect (Terraform, AWS us-east-2). Ver [CLAUDE.md](CLAUDE.md).

## Primeira subida da homologação

1. Bootstrap já rodado (OIDC, papéis, bucket de estado, orçamento).
2. (Nada a configurar no GitHub: os ARNs dos papéis estão no workflow.)
3. Merge deste repositório na `main` → `apply` cria rede, ALB, ECR, RDS e ECS (serviços com 0 tarefas).
4. Na GoDaddy: CNAME de validação do ACM (output `acm_validation_records`) e CNAME `hml` → `alb_dns_name`.
5. Com o certificado emitido: `certificate_validated = true` e `*_desired_count = 1` depois que as imagens existirem no ECR.

## Custo estimado da homologação (us-east-2, por mês, sem medição)

| Item | US$ |
| --- | --- |
| ALB | ~17 |
| Fargate, 2 tarefas de 0,25 vCPU / 0,5 GB | ~18 |
| RDS db.t4g.micro + 20 GB gp3 | ~14 |
| IPv4 públicos (ALB e tarefas) | ~15 |
| Logs, ECR, Secrets Manager | ~3 |
| **Total** | **~67** |

Com os serviços em 0 tarefas, o custo cai para ~40 (ALB, RDS e IPs do ALB).
