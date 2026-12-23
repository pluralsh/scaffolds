output "postgres_host" {
  value = module.pg.private_ip_address
}

output "postgres_ca" {
  description = "Server CA for n8n's encrypted Cloud SQL connection"
  value       = module.pg.instance_server_ca_cert[0].cert
  sensitive   = true
}

output "postgres_password" {
  description = "The database password"
  value       = random_password.password.result
  sensitive   = true
}

output "encryption_key" {
  value = random_password.encryption_key.result
  sensitive = true
}
