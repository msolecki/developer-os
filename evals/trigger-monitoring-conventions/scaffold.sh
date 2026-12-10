#!/bin/sh
# Terraform for one checkout Lambda and an SNS topic, with no alarm: adding one should load
# monitoring-conventions without the prompt naming it. Nothing is applied; terraform need not be installed.
set -eu
d=${1:-$PWD}
cd "$d"
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p infra
cat > infra/main.tf <<'TF'
resource "aws_lambda_function" "checkout" {
  function_name = "checkout"
  role          = "arn:aws:iam::123456789012:role/checkout"
  handler       = "index.handler"
  runtime       = "nodejs20.x"
  filename      = "checkout.zip"
}

resource "aws_sns_topic" "oncall" {
  name = "oncall"
}
TF
git add -A
git commit -q -m "infra: checkout lambda"
