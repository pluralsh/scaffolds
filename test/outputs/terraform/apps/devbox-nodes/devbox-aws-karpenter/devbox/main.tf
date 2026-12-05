data "plural_service_context" "cluster" {
  name = "plrl/clusters/${var.cluster_handle}"
}

locals {
  cluster_context = jsondecode(data.plural_service_context.cluster.configuration)
  cluster_name    = local.cluster_context.cluster_name
  subnet_ids      = try(local.cluster_context.private_subnets, local.cluster_context.subnet_ids)
  # Every devbox pool's node role shares this prefix, which the Karpenter controller may pass to EC2 (at most
  # 24 + 8 + 32 characters, within IAM's 64).
  node_role_prefix = "${substr(local.cluster_name, 0, 24)}-devbox-"
  node_role_name   = "${local.node_role_prefix}${var.pool}"
}

data "aws_eks_cluster" "cluster" {
  name = local.cluster_name

  lifecycle {
    postcondition {
      condition     = try(self.access_config[0].authentication_mode, "CONFIG_MAP") != "CONFIG_MAP"
      error_message = "Cluster ${local.cluster_name} only authenticates through the aws-auth ConfigMap. Devbox nodes join through EKS access entries: set its authentication mode to API (or API_AND_CONFIG_MAP) first."
    }
    # Agent Substrate issues every workload certificate through pod certificates, which EKS serves from 1.37.
    postcondition {
      condition     = try(tonumber(regex("^1\\.(\\d+)", self.version)[0]) >= 37, true)
      error_message = "Cluster ${local.cluster_name} runs Kubernetes ${self.version}; devboxes need 1.37 or newer, where Agent Substrate's pod certificates are served."
    }
  }
}

# The node security group of terraform-aws-modules/eks, which the cluster's other nodes (and CoreDNS) run in and
# which only accepts traffic from its own members. Clusters without one match nothing.
data "aws_security_groups" "cluster_nodes" {
  filter {
    name   = "vpc-id"
    values = [data.aws_eks_cluster.cluster.vpc_config[0].vpc_id]
  }
  filter {
    name   = "tag:Name"
    values = ["${local.cluster_name}-node"]
  }
}

locals {
  node_security_group_ids = distinct(concat(
    [data.aws_eks_cluster.cluster.vpc_config[0].cluster_security_group_id],
    data.aws_security_groups.cluster_nodes.ids,
  ))
}
