# ☁️ Infraestrutura AWS com Terraform — solucaoemnuvem.com.br

> Projeto completo de infraestrutura como código (IaC) provisionando uma instância EC2 com VPC, IP Elástico, DNS via Route 53 e HTTPS com Let's Encrypt.

---

## 📋 Índice

- [Visão Geral](#visão-geral)
- [Arquitetura](#arquitetura)
- [Tecnologias Utilizadas](#tecnologias-utilizadas)
- [Pré-requisitos](#pré-requisitos)
- [Estrutura do Projeto](#estrutura-do-projeto)
- [Como Provisionar](#como-provisionar)
- [Acesso à Instância (SSM)](#acesso-à-instância-ssm)
- [DNS e Domínio](#dns-e-domínio)
- [SSL/HTTPS](#sslhttps)
- [Destruir a Infraestrutura](#destruir-a-infraestrutura)
- [Aprendizados](#aprendizados)

---

## Visão Geral

Este projeto provisiona uma infraestrutura completa na AWS utilizando **Terraform**, seguindo boas práticas de segurança e IaC. O objetivo foi aprender na prática como criar e gerenciar recursos de nuvem de forma automatizada e reproduzível.

**Resultado final:**
- ✅ `https://solucaoemnuvem.com.br` no ar com cadeado
- ✅ Acesso seguro à instância sem expor porta SSH
- ✅ Toda infraestrutura versionada como código

---

## Arquitetura

```
Internet
    │
    ▼
Route 53 (DNS)
solucaoemnuvem.com.br → Elastic IP
    │
    ▼
Internet Gateway
    │
    ▼
VPC (10.0.0.0/16)
 └── Subnet Pública (10.0.1.0/24)
      └── Security Group (HTTP :80 + HTTPS :443)
           └── EC2 — Amazon Linux 2023 (t3.micro)
                ├── IAM Role → SSM (sem SSH!)
                ├── Nginx (servidor web)
                ├── Certbot (SSL Let's Encrypt)
                └── Elastic IP (fixo)
```

---

## Tecnologias Utilizadas

| Tecnologia | Função |
|---|---|
| **Terraform** | Provisionamento de infraestrutura como código |
| **AWS VPC** | Rede privada virtual isolada |
| **AWS EC2** | Servidor virtual (t3.micro) |
| **AWS IAM** | Controle de acesso e permissões |
| **AWS SSM** | Acesso seguro à instância sem SSH |
| **AWS Elastic IP** | IP público fixo |
| **AWS Route 53** | Gerenciamento de DNS |
| **Nginx** | Servidor web |
| **Certbot + Let's Encrypt** | Certificado SSL gratuito e automático |
| **Amazon Linux 2023** | Sistema operacional da instância |

---

## Pré-requisitos

- [Terraform](https://developer.hashicorp.com/terraform/install) instalado
- [AWS CLI](https://aws.amazon.com/cli/) instalado e configurado
- Conta AWS com permissões para EC2, VPC, IAM, Route 53
- Domínio registrado (Registro.br ou outro registrador)

```bash
# Verificar instalações
terraform -v
aws --version
aws sts get-caller-identity
```

---

## Estrutura do Projeto

```
meu-projeto/
├── main.tf           # Todos os recursos AWS
├── variables.tf      # Declaração das variáveis
├── outputs.tf        # Outputs (IPs, IDs, nameservers)
└── terraform.tfvars  # Valores das variáveis (não commitar!)
```

> ⚠️ **Nunca commite o `terraform.tfvars`** — adicione ao `.gitignore`

---

## Como Provisionar

### 1. Clone o projeto e entre na pasta

```bash
git clone <seu-repositorio>
cd meu-projeto
```

### 2. Configure o `terraform.tfvars`

```hcl
aws_region   = "us-east-1"
project_name = "solucaoemnuvem"
```

### 3. Inicialize o Terraform

```bash
terraform init
```

### 4. Visualize o plano

```bash
terraform plan
```

### 5. Provisione a infraestrutura

```bash
terraform apply
```

### 6. Anote os outputs

```bash
terraform output
```

Exemplo de saída:
```
elastic_ip       = "35.174.224.180"
instance_id      = "i-0abc123def456"
nameservers      = ["ns-703.awsdns-23.net", ...]
vpc_id           = "vpc-0abc123"
```

---

## Acesso à Instância (SSM)

Este projeto **não utiliza SSH nem expõe a porta 22**. O acesso é feito via **AWS Systems Manager Session Manager** — muito mais seguro.

### Via AWS CLI

```bash
aws ssm start-session --target $(terraform output -raw instance_id)
```

### Via AWS Console

```
EC2 → Seleciona a instância → Connect → Session Manager → Connect
```

### Por que SSM é melhor que SSH?

| | SSH | SSM |
|---|---|---|
| Porta exposta | ✅ Porta 22 aberta | ❌ Nenhuma porta extra |
| Key Pair | Necessário | Não necessário |
| Auditoria | Manual | Automática no CloudWatch |
| Controle de acesso | Por IP/chave | Por IAM |

---

## DNS e Domínio

O domínio `solucaoemnuvem.com.br` está registrado no **Registro.br** com os nameservers apontando para o **Route 53**.

### Nameservers configurados no Registro.br

```
ns-703.awsdns-23.net
ns-1545.awsdns-01.co.uk
ns-9.awsdns-01.com
ns-1388.awsdns-45.org
```

### Records criados no Route 53 via Terraform

| Nome | Tipo | Destino |
|---|---|---|
| `solucaoemnuvem.com.br` | A | Elastic IP |
| `www.solucaoemnuvem.com.br` | A | Elastic IP |

### Verificar propagação DNS

```bash
# Consulta direta no nameserver da AWS
dig A solucaoemnuvem.com.br @ns-703.awsdns-23.net

# Verificar propagação global
# https://dnschecker.org/#A/solucaoemnuvem.com.br
```

---

## SSL/HTTPS

O certificado SSL é gerenciado pelo **Certbot + Let's Encrypt**, instalado diretamente na EC2 via `user_data`.

### Como o certificado foi emitido

```bash
# Rodado via SSM na primeira configuração
sudo certbot --nginx \
  -d solucaoemnuvem.com.br \
  -d www.solucaoemnuvem.com.br \
  --non-interactive \
  --agree-tos \
  --email seu@email.com.br
```

### Renovação automática

O Certbot configura automaticamente um timer de renovação. Para verificar:

```bash
# Status do timer
sudo systemctl status certbot-renew.timer

# Simular renovação
sudo certbot renew --dry-run
```

> ✅ O certificado é renovado automaticamente a cada **90 dias**

### Resultado

- `https://solucaoemnuvem.com.br` → ✅ HTTPS com cadeado
- `http://solucaoemnuvem.com.br` → ↩️ Redireciona para HTTPS

---

## Destruir a Infraestrutura

```bash
# Remove todos os recursos criados pelo Terraform
terraform destroy
```

> ⚠️ Isso remove **todos** os recursos. Use com cuidado em produção.

---

## Aprendizados

Este projeto cobriu na prática os seguintes conceitos:

- **IaC com Terraform** — declarar infraestrutura como código, versionável e reproduzível
- **VPC** — criar uma rede isolada com subnet pública, Internet Gateway e Route Table
- **Security Groups** — controle de tráfego de rede sem expor portas desnecessárias
- **EC2 + user_data** — provisionar servidor já configurado na inicialização
- **IAM Role + Instance Profile** — conceder permissões à EC2 de forma segura
- **SSM Session Manager** — acesso à instância sem SSH e sem expor portas
- **Elastic IP** — garantir que o IP não mude após reinicializações
- **Route 53** — gerenciar DNS como código e integrar com domínio externo
- **Certbot + Let's Encrypt** — emitir e renovar certificado SSL gratuitamente
- **Nginx** — configurar servidor web com virtual host por domínio

---

## 📎 Referências

- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [AWS SSM Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager.html)
- [Let's Encrypt](https://letsencrypt.org)
- [Certbot Docs](https://certbot.eff.org)
- [Route 53 Developer Guide](https://docs.aws.amazon.com/route53)

---

*Projeto desenvolvido como estudo prático de infraestrutura na AWS com Terraform.*