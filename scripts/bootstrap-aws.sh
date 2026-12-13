#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# One-time AWS bootstrap. Run after `aws configure` (or `aws configure sso`)
# with an administrator identity of YOUR OWN account:
#
#   GITHUB_REPO=myuser/lost-and-found BUDGET_EMAIL=me@example.com AWS_REGION=eu-north-1 \
#     ./scripts/bootstrap-aws.sh
#
# Creates:
#   1. A USD 5 monthly cost budget with e-mail alerts
#   2. A versioned, encrypted, private S3 bucket for Terraform remote state
#   3. The GitHub OIDC identity provider and an IAM role GitHub Actions assumes
# -----------------------------------------------------------------------------
set -euo pipefail

# On Windows (Git Bash) the aws CLI prints CRLF line endings - strip them.
aws() { command aws "$@" | tr -d '\r'; }
trap 'rm -f .lostfound-trust.json' EXIT

: "${GITHUB_REPO:?Set GITHUB_REPO=<github-user>/<repo-name>}"
: "${BUDGET_EMAIL:?Set BUDGET_EMAIL to the address that receives budget alerts}"
REGION="${AWS_REGION:-eu-north-1}"
BUDGET_AMOUNT="${BUDGET_AMOUNT:-5}"

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
STATE_BUCKET="lostfound-tfstate-${ACCOUNT_ID}"
ROLE_NAME="lostfound-github-actions"
OIDC_URL="token.actions.githubusercontent.com"
OIDC_ARN="arn:aws:iam::${ACCOUNT_ID}:oidc-provider/${OIDC_URL}"

echo ">> Account ${ACCOUNT_ID}, region ${REGION}"

echo ">> 1. Budget alert (USD ${BUDGET_AMOUNT}/month)"
aws budgets create-budget --account-id "$ACCOUNT_ID" \
  --budget "{\"BudgetName\":\"lostfound-monthly\",\"BudgetLimit\":{\"Amount\":\"${BUDGET_AMOUNT}\",\"Unit\":\"USD\"},\"TimeUnit\":\"MONTHLY\",\"BudgetType\":\"COST\"}" \
  --notifications-with-subscribers "[
    {\"Notification\":{\"NotificationType\":\"ACTUAL\",\"ComparisonOperator\":\"GREATER_THAN\",\"Threshold\":50,\"ThresholdType\":\"PERCENTAGE\"},\"Subscribers\":[{\"SubscriptionType\":\"EMAIL\",\"Address\":\"${BUDGET_EMAIL}\"}]},
    {\"Notification\":{\"NotificationType\":\"ACTUAL\",\"ComparisonOperator\":\"GREATER_THAN\",\"Threshold\":100,\"ThresholdType\":\"PERCENTAGE\"},\"Subscribers\":[{\"SubscriptionType\":\"EMAIL\",\"Address\":\"${BUDGET_EMAIL}\"}]},
    {\"Notification\":{\"NotificationType\":\"FORECASTED\",\"ComparisonOperator\":\"GREATER_THAN\",\"Threshold\":100,\"ThresholdType\":\"PERCENTAGE\"},\"Subscribers\":[{\"SubscriptionType\":\"EMAIL\",\"Address\":\"${BUDGET_EMAIL}\"}]}
  ]" 2>/dev/null && echo "   budget created" || echo "   (budget already exists)"

echo ">> 2. Terraform state bucket ${STATE_BUCKET}"
if ! aws s3api head-bucket --bucket "$STATE_BUCKET" 2>/dev/null; then
  if [ "$REGION" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "$STATE_BUCKET" --region "$REGION" >/dev/null
  else
    aws s3api create-bucket --bucket "$STATE_BUCKET" --region "$REGION" \
      --create-bucket-configuration LocationConstraint="$REGION" >/dev/null
  fi
fi
aws s3api put-bucket-versioning --bucket "$STATE_BUCKET" --versioning-configuration Status=Enabled
aws s3api put-public-access-block --bucket "$STATE_BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-encryption --bucket "$STATE_BUCKET" --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

echo ">> 3. GitHub OIDC provider + role"
if ! aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$OIDC_ARN" >/dev/null 2>&1; then
  aws iam create-open-id-connect-provider --url "https://${OIDC_URL}" \
    --client-id-list sts.amazonaws.com \
    --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1 >/dev/null
fi

cat > .lostfound-trust.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Federated": "${OIDC_ARN}" },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": { "${OIDC_URL}:aud": "sts.amazonaws.com" },
      "StringLike": {
        "${OIDC_URL}:sub": [
          "repo:${GITHUB_REPO}:ref:refs/heads/main",
          "repo:${GITHUB_REPO}:pull_request"
        ]
      }
    }
  }]
}
EOF
if aws iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1; then
  # Never overwrite an existing trust policy: it may already contain GitHub's immutable
  # subject format (repo:<owner>@<id>/<repo>@<id>:...), which this template does not have.
  echo "   role ${ROLE_NAME} already exists - trust policy left unchanged"
else
  aws iam create-role --role-name "$ROLE_NAME" --assume-role-policy-document file://.lostfound-trust.json \
    --description "GitHub Actions (OIDC) for the Lost & Found project" >/dev/null
fi
# PowerUserAccess covers S3, Lambda, Secrets Manager, CloudWatch; IAMFullAccess is needed for
# the Lambda role and the API's IAM user. (See README "What we would improve" for tightening.)
aws iam attach-role-policy --role-name "$ROLE_NAME" --policy-arn arn:aws:iam::aws:policy/PowerUserAccess
aws iam attach-role-policy --role-name "$ROLE_NAME" --policy-arn arn:aws:iam::aws:policy/IAMFullAccess
ROLE_ARN=$(aws iam get-role --role-name "$ROLE_NAME" --query Role.Arn --output text)

cat > "$(dirname "$0")/../infra/backend-aws.hcl" <<EOF
bucket       = "${STATE_BUCKET}"
key          = "aws.tfstate"
region       = "${REGION}"
encrypt      = true
use_lockfile = true
EOF

cat <<EOF

=============================================================================
 AWS bootstrap done. Add these as GitHub *variables*:

   AWS_ROLE_ARN       = ${ROLE_ARN}
   AWS_REGION         = ${REGION}
   TFSTATE_S3_BUCKET  = ${STATE_BUCKET}

 infra/backend-aws.hcl was written for local runs (it is git-ignored).
=============================================================================
EOF

if command -v gh >/dev/null 2>&1 && [ "${SET_GH_VARS:-yes}" = "yes" ]; then
  echo ">> gh CLI found - setting the GitHub variables on ${GITHUB_REPO}"
  gh variable set AWS_ROLE_ARN      -R "$GITHUB_REPO" -b "$ROLE_ARN"
  gh variable set AWS_REGION        -R "$GITHUB_REPO" -b "$REGION"
  gh variable set TFSTATE_S3_BUCKET -R "$GITHUB_REPO" -b "$STATE_BUCKET"
fi
