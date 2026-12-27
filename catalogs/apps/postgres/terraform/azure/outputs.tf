output "db_host" {
  value = azurerm_postgresql_flexible_server.postgres.fqdn
}

output "db_user" {
  value = azurerm_postgresql_flexible_server.postgres.administrator_login
  sensitive = true
}

output "db_password" {
  value = azurerm_postgresql_flexible_server.postgres.administrator_password
  sensitive = true
}

output "db_name" {
  description = "The name of the database"
  value       = azurerm_postgresql_flexible_server_database.postgres.name
}

output "db_url" {
  value = format("postgresql://%s:%s@%s:5432/%s",
    replace(urlencode(azurerm_postgresql_flexible_server.postgres.administrator_login), "+", "%20"),
    random_password.db_password.result,
    azurerm_postgresql_flexible_server.postgres.fqdn,
    replace(urlencode(azurerm_postgresql_flexible_server_database.postgres.name), "+", "%20"),
  )
  sensitive = true
}
