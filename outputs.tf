output "vpc_id" {
  description = "ID da VPC"
  value       = aws_vpc.main.id
}

output "subnet_id" {
  description = "ID da Subnet pública"
  value       = aws_subnet.public.id
}

output "instance_id" {
  description = "ID da EC2 (use para SSM)"
  value       = aws_instance.web.id
}

output "elastic_ip" {
  description = "IP Elástico público"
  value       = aws_eip.web.public_ip
}

output "route53_zone_id" {
  description = "ID da Hosted Zone no Route 53"
  value       = aws_route53_zone.main.zone_id
}

output "nameservers" {
  description = "Nameservers para configurar no Registro.br"
  value       = aws_route53_zone.main.name_servers
}