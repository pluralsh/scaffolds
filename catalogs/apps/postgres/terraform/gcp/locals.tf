locals {
  db_url = format("postgresql://%s:%s@%s:5432/%s",
    replace(urlencode(var.user_name), "+", "%20"),
    random_password.password.result,
    try(module.pg.private_ip_address, ""),
    replace(urlencode(var.db_name), "+", "%20"),
  )
  ctx_network = jsondecode(data.plural_service_context.network.configuration)
  ctx_mgmt = jsondecode(data.plural_service_context.mgmt.configuration)
}