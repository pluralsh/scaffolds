variable "cluster_handle" {
  type    = string
  default = "devbox-aws-karpenter"
}

variable "region" {
  type    = string
  default = "us-east-2"
}

variable "pool" {
  type    = string
  default = "team-two"
}

variable "install_karpenter" {
  type        = bool
  default     = false
  description = "create the Karpenter controller's IAM, pod identity and interruption queue, once per cluster"
}

variable "install_substrate" {
  type        = bool
  default     = false
  description = "create Agent Substrate's snapshot storage and the workload identities of ate-api-server and atelet"
}

variable "install_snapshot_controller" {
  type        = bool
  default     = false
  description = "install the EKS snapshot-controller add-on (VolumeSnapshot CRDs and controller) Block homes need, once per cluster"
}
