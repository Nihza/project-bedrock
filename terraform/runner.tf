
data "aws_ssm_parameter" "amazon_linux_2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# GitHub Actions self-hosted runner security group
resource "aws_security_group" "github_runner" {
  name        = "${var.project_name}-github-runner-sg"
  description = "Security group for Project Bedrock GitHub Actions runner"
  vpc_id      = aws_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-github-runner-sg"
  })
}

# Allow outbound traffic
resource "aws_vpc_security_group_egress_rule" "github_runner_outbound" {
  security_group_id = aws_security_group.github_runner.id
  description       = "Allow runner outbound connectivity"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# Allow runner to reach the EKS API
resource "aws_vpc_security_group_ingress_rule" "eks_from_github_runner" {
  security_group_id            = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id
  referenced_security_group_id = aws_security_group.github_runner.id

  description = "Allow GitHub runner to access EKS API"
  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443
}

# IAM role for SSM management
resource "aws_iam_role" "github_runner" {
  name = "${var.project_name}-github-runner-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = var.common_tags
}

resource "aws_iam_role_policy_attachment" "github_runner_ssm" {
  role       = aws_iam_role.github_runner.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "github_runner" {
  name = "${var.project_name}-github-runner-profile"
  role = aws_iam_role.github_runner.name
}

# Dedicated runner instance

resource "aws_instance" "github_runner" {
  ami                    = data.aws_ssm_parameter.amazon_linux_2023.value
  instance_type          = "t3.small"
  subnet_id              = aws_subnet.private[1].id
  vpc_security_group_ids = [aws_security_group.github_runner.id]
  iam_instance_profile   = aws_iam_instance_profile.github_runner.name

  associate_public_ip_address = false

  user_data = <<-EOF
    #!/bin/bash
    set -euo pipefail

    exec > >(tee /var/log/bedrock-runner-bootstrap.log) 2>&1

    dnf install -y tar gzip jq git python3 python3-pip \
      awscli libicu openssl-libs krb5-libs zlib

    id actions &>/dev/null || useradd --create-home --shell /bin/bash actions

    # Retrieve GitHub App credentials from Secrets Manager
    for attempt in $(seq 1 12); do
      if aws secretsmanager get-secret-value \
        --secret-id ${aws_secretsmanager_secret.github_runner.arn} \
        --region ${var.aws_region} \
        --query SecretString \
        --output text > /run/bedrock-github-app.json; then
        break
      fi
      sleep 10
    done

    test -s /run/bedrock-github-app.json
    chmod 600 /run/bedrock-github-app.json

    python3 -m venv /opt/bedrock-runner-venv
    /opt/bedrock-runner-venv/bin/pip install --quiet 'PyJWT[crypto]'

    cat > /usr/local/bin/register-bedrock-runner.py <<'PYTHON'
    import json, time, os, jwt
    from urllib.request import Request, urlopen

    with open("/run/bedrock-github-app.json") as f:
        secret = json.load(f)

    now = int(time.time())
    app_jwt = jwt.encode({
        "iat": now - 60,
        "exp": now + 540,
        "iss": str(secret["app_id"])
    }, secret["private_key"], algorithm="RS256")

    def post(url, token):
        req = Request(url, data=b"{}", headers={
            "Accept": "application/vnd.github+json",
            "Authorization": "Bearer " + token,
            "X-GitHub-Api-Version": "2022-11-28"
        }, method="POST")
        with urlopen(req, timeout=30) as response:
            return json.loads(response.read())

    installation = post(
        "https://api.github.com/app/installations/"
        + str(secret["installation_id"]) + "/access_tokens",
        app_jwt
    )

    registration = post(
        "https://api.github.com/repos/Nihza/project-bedrock/"
        "actions/runners/registration-token",
        installation["token"]
    )

    with open("/run/bedrock-runner-token", "w") as f:
        f.write(registration["token"])

    os.chmod("/run/bedrock-runner-token", 0o600)
    PYTHON

    chmod 700 /usr/local/bin/register-bedrock-runner.py
    /opt/bedrock-runner-venv/bin/python /usr/local/bin/register-bedrock-runner.py

    RUNNER_VERSION=$(curl -fsSL \
      https://api.github.com/repos/actions/runner/releases/latest \
      | jq -r '.tag_name | ltrimstr("v")')

    mkdir -p /home/actions/actions-runner

    curl -fsSL \
      "https://github.com/actions/runner/releases/download/v$RUNNER_VERSION/actions-runner-linux-x64-$RUNNER_VERSION.tar.gz" \
      -o /tmp/actions-runner.tar.gz

    tar -xzf /tmp/actions-runner.tar.gz -C /home/actions/actions-runner
    rm -f /tmp/actions-runner.tar.gz

    cd /home/actions/actions-runner
    chown -R actions:actions /home/actions/actions-runner

    RUNNER_TOKEN=$(cat /run/bedrock-runner-token)

    runuser -u actions -- ./config.sh \
      --url https://github.com/Nihza/project-bedrock \
      --token "$RUNNER_TOKEN" \
      --name bedrock-github-runner \
      --labels bedrock-deploy \
      --work _work \
      --unattended \
      --replace

    unset RUNNER_TOKEN
    rm -f /run/bedrock-runner-token /run/bedrock-github-app.json

    ./svc.sh install actions
    ./svc.sh start

    echo "Project Bedrock runner bootstrap completed."
  EOF

  depends_on = [
    aws_iam_role_policy_attachment.github_runner_ssm,
    aws_iam_role_policy.github_runner_secret
  ]

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-github-runner"
  })
}


resource "aws_iam_role_policy" "github_runner_secret" {
  name = "${var.project_name}-github-runner-secret"
  role = aws_iam_role.github_runner.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "secretsmanager:GetSecretValue"
      ]
      Resource = aws_secretsmanager_secret.github_runner.arn
    }]
  })
}