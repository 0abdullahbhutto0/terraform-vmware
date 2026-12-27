variable "vmrest_endpoint" {
  type    = string
  default = "http://127.0.0.1:8697/api"
}

variable "vmrest_user" {
  type        = string
  description = "Username for VMware Workstation vmrest API"
}

variable "vmrest_password" {
  type      = string
  sensitive = true
}

variable "base_vm_id" {
  type        = string
  description = "VMware Workstation ID of ubuntu-base"
}

variable "ssh_user" {
  type        = string
  description = "SSH username for the cloned Ubuntu VMs"
}

variable "ssh_password" {
  type      = string
  sensitive = true
}

variable "db_password" {
  type        = string
  sensitive   = true
  description = "Password for the PostgreSQL tf_app user"
}

variable "vm_state" {
  type    = string
  default = "on"
}