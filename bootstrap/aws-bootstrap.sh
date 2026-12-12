#!/usr/bin/env bash
# Shop Protect - bootstrap da conta AWS (rodar UMA vez no AWS CloudShell)
# Cria: confiança OIDC com o GitHub, papéis IAM para o GitHub Actions,
# bucket do estado do Terraform e alerta de orçamento.
# Pode rodar de novo sem problema: cada passo verifica se já existe.
#
# Uso:
#   GITHUB_OWNER=<conta-ou-organizacao> BUDGET_EMAIL=<seu-email> bash aws-bootstrap.sh
set -euo pipefail

: "${GITHUB_OWNER:?Defina GITHUB_OWNER (conta ou organização do GitHub)}"
: "${BUDGET_EMAIL:?Defina BUDGET_EMAIL (e-mail que recebe os alertas de custo)}"
REGION="${REGION:-sa-east-1}"
STATE_REGION="${STATE_REGION:-$REGION}"
BUDGET_USD="${BUDGET_USD:-80}"
# O "sub" do token OIDC do GitHub inclui IDs imutáveis: repo:<owner>@<owner_id>/<repo>@<repo_id>:...
GITHUB_OWNER_ID="${GITHUB_OWNER_ID:-368313140}"
INFRA_REPO_ID="${INFRA_REPO_ID:-1494268491}"

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
OIDC_URL="token.actions.githubusercontent.com"
OIDC_ARN="arn:aws:iam::${ACCOUNT_ID}:oidc-provider/${OIDC_URL}"
STATE_BUCKET="shop-protect-tfstate-${ACCOUNT_ID}"

echo "Conta: ${ACCOUNT_ID} | Região: ${REGION} | GitHub: ${GITHUB_OWNER}"

# 1. Provedor OIDC do GitHub
if aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$OIDC_ARN" >/dev/null 2>&1; then
  echo "[ok] Provedor OIDC já existe"
else
  aws iam create-open-id-connect-provider \
    --url "https://${OIDC_URL}" \
    --client-id-list sts.amazonaws.com >/dev/null
  echo "[criado] Provedor OIDC"
fi

# 2. Papéis IAM
#    - shop-protect-gha-apply: só a branch main do repositório de infra (aplica o Terraform)
#    - shop-protect-gha-plan:  PRs do repositório de infra (somente leitura, para o terraform plan)
#    Os papéis de deploy da api e do web são criados depois pelo próprio Terraform, com permissão mínima.
make_trust() {
  local sub="$1"
  cat <<JSON
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Federated": "${OIDC_ARN}" },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": { "${OIDC_URL}:aud": "sts.amazonaws.com" },
      "StringLike":   { "${OIDC_URL}:sub": "${sub}" }
    }
  }]
}
JSON
}

ensure_role() {
  local name="$1" sub="$2" policy_arn="$3"
  if aws iam get-role --role-name "$name" >/dev/null 2>&1; then
    aws iam update-assume-role-policy --role-name "$name" --policy-document "$(make_trust "$sub")"
    echo "[ok] Papel ${name} já existe (confiança atualizada)"
  else
    aws iam create-role --role-name "$name" \
      --assume-role-policy-document "$(make_trust "$sub")" \
      --max-session-duration 3600 >/dev/null
    echo "[criado] Papel ${name}"
  fi
  aws iam attach-role-policy --role-name "$name" --policy-arn "$policy_arn"
}

# Permissão ampla no apply é provisória (ADR a registrar): será reduzida quando a infra estabilizar.
ensure_role shop-protect-gha-apply \
  "repo:${GITHUB_OWNER}@${GITHUB_OWNER_ID}/shop-protect-infra@${INFRA_REPO_ID}:ref:refs/heads/main" \
  arn:aws:iam::aws:policy/AdministratorAccess
ensure_role shop-protect-gha-plan \
  "repo:${GITHUB_OWNER}@${GITHUB_OWNER_ID}/shop-protect-infra@${INFRA_REPO_ID}:pull_request" \
  arn:aws:iam::aws:policy/ReadOnlyAccess

# 3. Bucket do estado do Terraform (versionado, criptografado, sem acesso público)
if aws s3api head-bucket --bucket "$STATE_BUCKET" 2>/dev/null; then
  echo "[ok] Bucket ${STATE_BUCKET} já existe"
else
  if [ "$STATE_REGION" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "$STATE_BUCKET" --region us-east-1 >/dev/null
  else
    aws s3api create-bucket --bucket "$STATE_BUCKET" --region "$STATE_REGION" \
      --create-bucket-configuration LocationConstraint="$STATE_REGION" >/dev/null
  fi
  echo "[criado] Bucket ${STATE_BUCKET}"
fi
aws s3api put-bucket-versioning --bucket "$STATE_BUCKET" --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$STATE_BUCKET" \
  --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws s3api put-public-access-block --bucket "$STATE_BUCKET" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

# 4. Alerta de orçamento (50%, 80% e 100% de BUDGET_USD por mês)
if aws budgets describe-budget --account-id "$ACCOUNT_ID" --budget-name shop-protect-mensal >/dev/null 2>&1; then
  echo "[ok] Orçamento já existe"
else
  notif() {
    printf '{"Notification":{"NotificationType":"ACTUAL","ComparisonOperator":"GREATER_THAN","Threshold":%s,"ThresholdType":"PERCENTAGE"},"Subscribers":[{"SubscriptionType":"EMAIL","Address":"%s"}]}' "$1" "$BUDGET_EMAIL"
  }
  aws budgets create-budget --account-id "$ACCOUNT_ID" \
    --budget "{\"BudgetName\":\"shop-protect-mensal\",\"BudgetLimit\":{\"Amount\":\"${BUDGET_USD}\",\"Unit\":\"USD\"},\"TimeUnit\":\"MONTHLY\",\"BudgetType\":\"COST\"}" \
    --notifications-with-subscribers "[$(notif 50),$(notif 80),$(notif 100)]"
  echo "[criado] Orçamento de US\$ ${BUDGET_USD}/mês com alertas para ${BUDGET_EMAIL}"
fi

echo
echo "Pronto. Copie estes valores para o Claude (não são segredos):"
echo "  AWS_ACCOUNT_ID=${ACCOUNT_ID}"
echo "  AWS_REGION=${REGION}"
echo "  TF_STATE_REGION=${STATE_REGION}"
echo "  TF_STATE_BUCKET=${STATE_BUCKET}"
echo "  ROLE_APPLY=arn:aws:iam::${ACCOUNT_ID}:role/shop-protect-gha-apply"
echo "  ROLE_PLAN=arn:aws:iam::${ACCOUNT_ID}:role/shop-protect-gha-plan"
