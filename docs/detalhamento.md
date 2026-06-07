# 📚 Explicação Completa do Código Terraform

> Documentação detalhada de cada bloco de código utilizado no projeto de infraestrutura AWS com Terraform.

---

## 📋 Índice

- [Parte 1 — Arquivos Base](#parte-1--arquivos-base)
- [Parte 2 — Provider e VPC](#parte-2--provider-e-vpc)
- [Parte 3 — Security Group](#parte-3--security-group)
- [Parte 4 — IAM + EC2 + Elastic IP](#parte-4--iam--ec2--elastic-ip)
- [Parte 5 — Route 53](#parte-5--route-53)
- [Parte 6 — SSL com Certbot](#parte-6--ssl-com-certbot)
- [Visão Geral — Como tudo se conecta](#visão-geral--como-tudo-se-conecta)

---

## Parte 1 — Arquivos Base

### `variables.tf` — O que são variáveis?

```hcl
variable "aws_region" {
  description = "Região AWS"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Nome do projeto"
  type        = string
  default     = "solucaoemnuvem"
}
```

**Entendendo:**

Pense nas variáveis como **caixinhas com nome**. Em vez de escrever `"solucaoemnuvem"` em 20 lugares diferentes, você declara uma vez e usa em todo o código.

```
variable "project_name" = "solucaoemnuvem"
                │
                └── usada em todo o main.tf como var.project_name
```

| Campo | O que faz |
|---|---|
| `description` | Explica para que serve a variável |
| `type` | Tipo do valor: `string`, `number`, `bool` |
| `default` | Valor padrão se ninguém informar outro |

---

### `terraform.tfvars` — Os valores reais

```hcl
aws_region   = "us-east-1"
project_name = "solucaoemnuvem"
```

**Entendendo:**

É a separação entre **declarar** e **valorar**:

```
variables.tf              terraform.tfvars
────────────              ────────────────
"existe uma variável  →   "o valor é
 chamada aws_region"       us-east-1"
```

> ⚠️ Este arquivo **nunca vai para o Git** porque pode conter senhas e chaves. Adicione ao `.gitignore`.

---

### `outputs.tf` — O que são outputs?

```hcl
output "elastic_ip" {
  description = "IP Elástico público"
  value       = aws_eip.web.public_ip
}

output "instance_id" {
  description = "ID da EC2"
  value       = aws_instance.web.id
}

output "nameservers" {
  description = "Nameservers do Route 53"
  value       = aws_route53_zone.main.name_servers
}
```

**Entendendo:**

Outputs são como **resultados impressos na tela** após o `terraform apply`. Você usa para ver informações importantes que a AWS gerou:

```
terraform apply
     │
     ▼
Criando recursos...
     │
     ▼
Outputs:
elastic_ip  = "35.174.224.180"   ← vem do output
instance_id = "i-0abc123"        ← vem do output
nameservers = ["ns-703..."]      ← vem do output
```

---

## Parte 2 — Provider e VPC

### Provider — Conectando com a AWS

```hcl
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
```

**Entendendo:**

O **provider** é o "plugin" que ensina o Terraform a falar com a AWS. Sem ele, o Terraform não sabe o que é uma EC2 ou VPC.

```
Terraform
    │
    │  usa o provider
    ▼
hashicorp/aws  ──────────────────► API da AWS
(plugin baixado                    (cria recursos
 no terraform init)                 na sua conta)
```

| Argumento | O que faz |
|---|---|
| `source` | De onde baixar o provider |
| `version = "~> 5.0"` | Usa a versão 5.x (qualquer 5.algo) |
| `region` | Em qual região da AWS criar tudo |

---

### VPC — Sua rede privada na AWS

```hcl
resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name    = "${var.project_name}-vpc"
    Project = var.project_name
  }
}
```

**Entendendo:**

VPC (Virtual Private Cloud) é como **alugar um pedaço da AWS só para você**. Nenhum outro cliente da AWS entra na sua VPC.

```
AWS (enorme data center)
┌─────────────────────────────┐
│  SUA VPC (10.0.0.0/16)      │  ← só seus recursos aqui
│  ┌─────────────────────┐    │
│  │  Subnet             │    │
│  │  EC2                │    │
│  └─────────────────────┘    │
└─────────────────────────────┘
```

| Argumento | O que faz |
|---|---|
| `cidr_block = "10.0.0.0/16"` | Faixa de IPs internos (65.536 IPs disponíveis) |
| `enable_dns_hostnames` | Recursos ganham nomes DNS internos |
| `tags` | Etiquetas para identificar no console AWS |

> 💡 O `${var.project_name}-vpc` vira `solucaoemnuvem-vpc` — o `${}` é interpolação de variável.

---

### Subnet — Subdivisão da VPC

```hcl
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.project_name}-subnet-public"
  }
}
```

**Entendendo:**

A Subnet é uma **divisão dentro da VPC**. É como dividir um terreno em lotes:

```
VPC (10.0.0.0/16) — terreno inteiro
 └── Subnet Pública (10.0.1.0/24) — um lote
      └── EC2 mora aqui
```

| Argumento | O que faz |
|---|---|
| `vpc_id` | Referência à VPC criada acima |
| `cidr_block = "10.0.1.0/24"` | Faixa menor (256 IPs) dentro da VPC |
| `availability_zone` | Datacenter físico da AWS (ex: us-east-1a) |
| `map_public_ip_on_launch` | EC2 criada aqui ganha IP público automaticamente |

> 💡 `vpc_id = aws_vpc.main.id` é uma referência — o Terraform sabe que precisa criar a VPC antes da Subnet!

---

### Internet Gateway — A porta para a internet

```hcl
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}
```

**Entendendo:**

O Internet Gateway é o **portão de entrada e saída** da sua VPC para a internet. Sem ele, nada entra nem sai.

```
Internet
    │
    ▼
Internet Gateway  ← sem isso, VPC é isolada do mundo
    │
    ▼
VPC → Subnet → EC2
```

---

### Route Table — As regras de tráfego

```hcl
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
```

**Entendendo:**

A Route Table é como uma **tábua de rotas**: define para onde vai cada pacote de dados.

```
route {
  cidr_block = "0.0.0.0/0"       ← qualquer destino
  gateway_id = internet_gateway   ← vai pelo portão da internet
}
```

| Argumento | O que faz |
|---|---|
| `cidr_block = "0.0.0.0/0"` | Qualquer IP de destino — ou seja, toda a internet |
| `gateway_id` | Manda o tráfego pelo Internet Gateway |

> 💡 A `route_table_association` **liga** a Route Table à Subnet — sem isso, a subnet não usa as rotas definidas.

---

## Parte 3 — Security Group

```hcl
resource "aws_security_group" "web" {
  name   = "${var.project_name}-sg-web"
  vpc_id = aws_vpc.main.id

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
```

**Entendendo:**

O Security Group é um **firewall virtual** da EC2. Controla o que entra (`ingress`) e o que sai (`egress`).

```
Internet
    │
    ▼
Security Group (porteiro)
    ├── porta 80?  ✅ pode entrar (HTTP)
    ├── porta 443? ✅ pode entrar (HTTPS)
    ├── porta 22?  ❌ bloqueado (SSH — não precisamos!)
    └── saída?     ✅ tudo liberado
    │
    ▼
EC2
```

| Argumento | O que faz |
|---|---|
| `ingress` | Tráfego **entrando** na EC2 |
| `egress` | Tráfego **saindo** da EC2 |
| `protocol = "-1"` | Todos os protocolos |
| `cidr_blocks = ["0.0.0.0/0"]` | Qualquer IP do mundo |

> 💡 Não abrimos a porta 22 (SSH) porque usamos SSM — muito mais seguro!

---

## Parte 4 — IAM + EC2 + Elastic IP

### IAM Role — Identidade da EC2

```hcl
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
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2_ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ec2_ssm" {
  name = "${var.project_name}-ec2-ssm-profile"
  role = aws_iam_role.ec2_ssm.name
}
```

**Entendendo:**

Na AWS, recursos precisam de **identidade** para acessar outros serviços. A IAM Role é como um **crachá de funcionário**:

```
assume_role_policy → "quem pode usar esse crachá?"
    └── ec2.amazonaws.com → só a EC2 pode usar

policy_attachment → "quais poderes esse crachá dá?"
    └── AmazonSSMManagedInstanceCore → pode usar o SSM

instance_profile → "como anexar o crachá na EC2?"
    └── ponte entre a Role e a instância EC2
```

> ⚠️ Sem a IAM Role, o SSM não consegue se conectar à EC2.

---

### AMI — Qual sistema operacional usar

```hcl
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}
```

**Entendendo:**

AMI é a **imagem do sistema operacional** da EC2. O bloco `data` busca informações sem criar recursos.

| Argumento | O que faz |
|---|---|
| `most_recent = true` | Sempre pega a versão mais nova |
| `owners = ["amazon"]` | Só imagens oficiais da Amazon |
| `filter` | Filtra pelo nome `al2023-ami-*` (Amazon Linux 2023) |

> 💡 Usando `data` + filtros, o Terraform sempre pega a AMI mais atualizada automaticamente — sem precisar atualizar o código!

---

### EC2 — A instância

```hcl
resource "aws_instance" "web" {
  ami                    = data.aws_ami.amazon_linux_2023.id
  instance_type          = "t3.micro"
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.web.id]
  iam_instance_profile   = aws_iam_instance_profile.ec2_ssm.name
  key_name               = null

  metadata_options {
    http_tokens = "required"
  }

  user_data = <<-EOF
    #!/bin/bash
    dnf update -y
    dnf install -y nginx python3-certbot-nginx
    systemctl enable nginx
    systemctl start nginx
    ...
  EOF

  user_data_replace_on_change = true
}
```

**Entendendo:**

Este é o **servidor propriamente dito**. Cada argumento tem uma função:

| Argumento | O que faz |
|---|---|
| `ami` | Sistema operacional (Amazon Linux 2023) |
| `instance_type` | Tamanho do servidor (t3.micro = 2 vCPU, 1GB RAM) |
| `subnet_id` | Em qual rede fica |
| `vpc_security_group_ids` | Qual firewall usar |
| `iam_instance_profile` | Qual crachá IAM usar (para SSM) |
| `key_name = null` | Sem chave SSH — usamos SSM! |
| `http_tokens = "required"` | IMDSv2 — proteção extra de segurança |
| `user_data` | Script que roda automaticamente na primeira inicialização |
| `user_data_replace_on_change` | Recria a EC2 se o script mudar |

**O `user_data` — Script de inicialização:**

```bash
#!/bin/bash
dnf update -y                               # atualiza o sistema
dnf install -y nginx python3-certbot-nginx  # instala nginx e certbot
systemctl enable nginx                      # nginx inicia com o sistema
systemctl start nginx                       # inicia agora
```

> 💡 O `user_data` roda **uma vez**, quando a EC2 liga pela primeira vez. É como um "script de boas-vindas" do servidor.

---

### Elastic IP — IP fixo

```hcl
resource "aws_eip" "web" {
  instance = aws_instance.web.id
  domain   = "vpc"
}
```

**Entendendo:**

Por padrão, quando uma EC2 reinicia, o IP muda. O Elastic IP **fixa o IP**:

```
SEM Elastic IP:
EC2 reinicia → IP muda → DNS quebra 💥

COM Elastic IP:
EC2 reinicia → IP continua o mesmo → tudo funciona ✅
```

| Argumento | O que faz |
|---|---|
| `instance` | Qual EC2 recebe o IP fixo |
| `domain = "vpc"` | IP dentro de VPC (padrão atual da AWS) |

---

## Parte 5 — Route 53

```hcl
resource "aws_route53_zone" "main" {
  name = "solucaoemnuvem.com.br"
}

resource "aws_route53_record" "root" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "solucaoemnuvem.com.br"
  type    = "A"
  ttl     = 300
  records = [aws_eip.web.public_ip]
}

resource "aws_route53_record" "www" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "www.solucaoemnuvem.com.br"
  type    = "A"
  ttl     = 300
  records = [aws_eip.web.public_ip]
}
```

**Entendendo — 3 conceitos:**

**1. Hosted Zone** — é a "pasta" do seu domínio no Route 53:
```
aws_route53_zone → cria a pasta "solucaoemnuvem.com.br"
    └── gera 4 nameservers que você colou no Registro.br
```

**2. Record tipo A** — a regra que diz "esse domínio = esse IP":
```
solucaoemnuvem.com.br     → A → 35.174.224.180 (Elastic IP)
www.solucaoemnuvem.com.br → A → 35.174.224.180 (Elastic IP)
```

**3. TTL (Time to Live)** — por quanto tempo outros servidores guardam em cache:

| TTL | Comportamento |
|---|---|
| Baixo (300 = 5min) | Propaga mudanças mais rápido |
| Alto (86400 = 1 dia) | Menos consultas ao Route 53 (mais barato) |

---

## Parte 6 — SSL com Certbot

O Certbot foi rodado **manualmente via SSM** após o deploy — não é código Terraform, mas é parte fundamental da infraestrutura.

```bash
sudo certbot --nginx \
  -d solucaoemnuvem.com.br \
  -d www.solucaoemnuvem.com.br \
  --non-interactive \
  --agree-tos \
  --email seu@email.com.br
```

**Entendendo cada flag:**

| Flag | O que faz |
|---|---|
| `--nginx` | Configura o Nginx automaticamente |
| `-d` | Domínio que receberá o certificado |
| `--non-interactive` | Não faz perguntas — roda automaticamente |
| `--agree-tos` | Aceita os termos do Let's Encrypt |
| `--email` | Email para avisos de expiração |

**O que o Certbot faz por baixo:**

```
1. Cria arquivo em /.well-known/acme-challenge/
        │
        ▼
2. Let's Encrypt acessa http://solucaoemnuvem.com.br/.well-known/...
   "esse servidor existe e você é o dono?" ✅
        │
        ▼
3. Certificado emitido e salvo em /etc/letsencrypt/
        │
        ▼
4. Nginx reconfigurado automaticamente para HTTPS
        │
        ▼
5. Timer criado para renovar a cada 90 dias ✅
```

**Verificar renovação automática:**

```bash
# Status do timer de renovação
sudo systemctl status certbot-renew.timer

# Simular uma renovação (sem renovar de verdade)
sudo certbot renew --dry-run
```

---

## Visão Geral — Como tudo se conecta

```
terraform.tfvars
  (valores)
      │
      ▼
variables.tf
  (variáveis)
      │
      ▼
main.tf
  ├── Provider ──────────────────► Conecta na AWS
  ├── VPC ───────────────────────► Rede isolada
  │    └── Subnet ───────────────► Subdivisão da rede
  │         └── Internet Gateway ► Porta para internet
  │              └── Route Table ► Regras de tráfego
  ├── Security Group ────────────► Firewall (80 + 443)
  ├── IAM Role ──────────────────► Crachá para SSM
  ├── EC2 ───────────────────────► Servidor
  │    ├── usa AMI ──────────────► Amazon Linux 2023
  │    ├── usa Subnet ───────────► Fica na rede certa
  │    ├── usa Security Group ───► Tem o firewall
  │    ├── usa IAM Profile ──────► Tem o crachá SSM
  │    └── user_data ────────────► Instala Nginx + Certbot
  ├── Elastic IP ────────────────► IP fixo na EC2
  └── Route 53 ─────────────────► DNS
       ├── Hosted Zone ──────────► Pasta do domínio
       ├── Record A (raiz) ──────► dominio.com.br → EC2
       └── Record A (www) ───────► www.dominio.com.br → EC2
                                        │
outputs.tf                              │
  (mostra IPs, IDs, nameservers) ◄──────┘
```

---

## 💡 Conceitos-chave para fixar

| Conceito | Analogia |
|---|---|
| **Provider** | Plugin que ensina o Terraform a falar com a AWS |
| **VPC** | Terreno alugado só para você dentro da AWS |
| **Subnet** | Lote dentro do terreno |
| **Internet Gateway** | Portão de entrada e saída do terreno |
| **Route Table** | Placa de sinalização — indica por onde o tráfego passa |
| **Security Group** | Porteiro — decide quem entra e quem sai |
| **IAM Role** | Crachá de identidade — define o que a EC2 pode fazer |
| **EC2** | O servidor em si |
| **AMI** | A imagem do sistema operacional instalado na EC2 |
| **user_data** | Script de boas-vindas — roda uma vez ao ligar |
| **Elastic IP** | IP fixo — não muda quando o servidor reinicia |
| **Route 53** | Agenda telefônica da internet — traduz domínio em IP |
| **Hosted Zone** | Pasta do seu domínio no Route 53 |
| **Record A** | Regra que diz "esse domínio = esse IP" |
| **TTL** | Por quanto tempo o DNS fica em cache |
| **Certbot** | Ferramenta que emite e renova o certificado SSL |
| **Let's Encrypt** | Autoridade que assina o certificado SSL gratuitamente |

---

*Documentação gerada como material de estudo do projeto de infraestrutura AWS com Terraform.*