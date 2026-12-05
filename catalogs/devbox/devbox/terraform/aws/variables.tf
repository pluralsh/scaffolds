variable "cluster_handle" {
  type    = string
  default = "{{ context.cluster }}"
}

variable "region" {
  type    = string
  default = "{{ context.region }}"
}

variable "pool" {
  type    = string
  default = "{{ context.pool }}"
}

variable "install_karpenter" {
  type        = bool
  default     = {% if context.installKarpenter == true or context.installKarpenter == "true" %}true{% else %}false{% endif %}
  description = "create the Karpenter controller's IAM, pod identity and interruption queue, once per cluster"
}

variable "install_substrate" {
  type        = bool
  default     = {% if context.substrate == true or context.substrate == "true" %}true{% else %}false{% endif %}
  description = "create Agent Substrate's snapshot storage and the workload identities of ate-api-server and atelet"
}

variable "install_snapshot_controller" {
  type        = bool
  default     = {% if context.substrate == true or context.substrate == "true" %}true{% else %}false{% endif %}
  description = "install the EKS snapshot-controller add-on (VolumeSnapshot CRDs and controller) Block homes need, once per cluster"
}
