locals {
  ctx_network = jsondecode(data.plural_service_context.network.configuration)
  db_url = format("postgresql://%s:%s@%s:5432/%s",
    replace(urlencode(var.user_name), "+", "%20"),
    random_password.password.result,
    coalesce(try(module.pg.db_instance_address, ""), "ignore"),
    replace(urlencode(var.db_name), "+", "%20"),
  )
  monitoring_role_name = var.monitoring_role == "" ? "${var.name}-PluralRDSMonitoringRole" : var.monitoring_role
}