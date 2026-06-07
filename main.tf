terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# ─── VPC ───────────────────────────────────────────────
resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name    = "${var.project_name}-vpc"
    Project = var.project_name
  }
}

# ─── SUBNET PÚBLICA ────────────────────────────────────
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = true

  tags = {
    Name    = "${var.project_name}-subnet-public"
    Project = var.project_name
  }
}

# ─── INTERNET GATEWAY ──────────────────────────────────
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name    = "${var.project_name}-igw"
    Project = var.project_name
  }
}

# ─── TABELA DE ROTAS ───────────────────────────────────
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name    = "${var.project_name}-rt-public"
    Project = var.project_name
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# ─── SECURITY GROUP ────────────────────────────────────
resource "aws_security_group" "web" {
  name        = "${var.project_name}-sg-web"
  description = "Permite HTTP, HTTPS"
  vpc_id      = aws_vpc.main.id

  # HTTP — mundo todo
  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTPS — mundo todo
  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Comando PING
  ingress {
    description = "Ping (ICMP)"
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Saída livre
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "${var.project_name}-sg-web"
    Project = var.project_name
  }
}

# ─── IAM ROLE ──────────────────────────────────────────
resource "aws_iam_role" "ec2_ssm" {
  name = "${var.project_name}-ec2-ssm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
    }]
  })

  tags = {
    Name    = "${var.project_name}-ec2-ssm-role"
    Project = var.project_name
  }
}

# Policy SSM anexada na Role
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2_ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Instance Profile — ponte entre a Role e a EC2
resource "aws_iam_instance_profile" "ec2_ssm" {
  name = "${var.project_name}-ec2-ssm-profile"
  role = aws_iam_role.ec2_ssm.name
}

# ─── AMI (Amazon Linux 2023 — mais recente) ────────────
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# ─── EC2 ───────────────────────────────────────────────
resource "aws_instance" "web" {
  ami                    = data.aws_ami.amazon_linux_2023.id
  instance_type          = "t3.micro"
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.web.id]
  iam_instance_profile   = aws_iam_instance_profile.ec2_ssm.name

  key_name = null

  metadata_options {
    http_tokens = "required" # IMDSv2 — boa prática de segurança
  }

  user_data = <<-EOF
    #!/bin/bash
    set -e

    # Atualiza o sistema
    dnf update -y

    # Instala o Nginx e o Certbot
    dnf install -y nginx python3-certbot-nginx

    # Habilita e inicia o Nginx
    systemctl enable nginx
    systemctl start nginx

    # Configura o Nginx para o domínio
    cat > /etc/nginx/conf.d/solucaoemnuvem.conf <<'NGINX'
    server {
        listen 80;
        server_name solucaoemnuvem.com.br www.solucaoemnuvem.com.br;

        location / {
            root /usr/share/nginx/html;
            index index.html;
        }
    }
    NGINX

    # Cria a página personalizada
    cat > /usr/share/nginx/html/index.html <<'HTML'
    <!DOCTYPE html>
    <html lang="pt-BR">
    <head>
      <meta charset="UTF-8" />
      <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
      <title>Solução em Nuvem</title>
      <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
          font-family: 'Segoe UI', sans-serif;
          background: linear-gradient(135deg, #0f2027, #203a43, #2c5364);
          min-height: 100vh;
          display: flex;
          align-items: center;
          justify-content: center;
          color: white;
        }
        .card {
          text-align: center;
          padding: 3rem 4rem;
          background: rgba(255,255,255,0.05);
          border: 1px solid rgba(255,255,255,0.1);
          border-radius: 16px;
          backdrop-filter: blur(10px);
        }
        h1 { font-size: 2.5rem; margin-bottom: 0.5rem; }
        p  { font-size: 1.1rem; opacity: 0.75; margin-top: 1rem; }
        .badge {
          display: inline-block;
          margin-top: 1.5rem;
          padding: 0.4rem 1rem;
          background: #00c9a7;
          border-radius: 999px;
          font-size: 0.85rem;
          font-weight: bold;
          color: #000;
        }
      </style>
    </head>
    <body>
      <div class="card">
        <h1>Solução em Nuvem</h1>
        <p>Infraestrutura provisionada com Terraform na AWS</p>
        <p>Nginx rodando em Amazon Linux</p>
        <span class="badge">Online</span>
      </div>
    </body>
    </html>
    HTML

    # Recarrega o Nginx com a nova config
    systemctl reload nginx

  EOF

  user_data_replace_on_change = true

  tags = {
    Name    = "${var.project_name}-web"
    Project = var.project_name
  }
}

# ─── ELASTIC IP ────────────────────────────────────────
resource "aws_eip" "web" {
  instance = aws_instance.web.id
  domain   = "vpc"

  tags = {
    Name    = "${var.project_name}-eip"
    Project = var.project_name
  }
}

# ─── ROUTE 53 — HOSTED ZONE ────────────────────────────
resource "aws_route53_zone" "main" {
  name = "solucaoemnuvem.com.br"

  tags = {
    Name    = "${var.project_name}-zone"
    Project = var.project_name
  }
}

# ─── RECORD A — raiz (@) ───────────────────────────────
# solucaoemnuvem.com.br → Elastic IP
resource "aws_route53_record" "root" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "solucaoemnuvem.com.br"
  type    = "A"
  ttl     = 300
  records = [aws_eip.web.public_ip]
}

# ─── RECORD A — www ────────────────────────────────────
# www.solucaoemnuvem.com.br → Elastic IP
resource "aws_route53_record" "www" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "www.solucaoemnuvem.com.br"
  type    = "A"
  ttl     = 300
  records = [aws_eip.web.public_ip]
}