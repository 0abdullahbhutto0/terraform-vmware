terraform {
  required_providers {
    vmworkstation = {
      source  = "elsudano/vmworkstation"
      version = "2.0.1"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.4"
    }
  }
}

provider "vmworkstation" {
  endpoint = var.vmrest_endpoint
  username = var.vmrest_user
  password = var.vmrest_password
  https    = false
  debug    = "NONE"
}

locals {
  nodes = {
    db = {
      denomination = "tf-ubuntu-db"
      description  = "Provisioned by Terraform"
      processors   = 2
      memory       = 2048
    }
    web = {
      denomination = "tf-ubuntu-web"
      description  = "Provisioned by Terraform"
      processors   = 2
      memory       = 2048
    }
  }
}

resource "vmworkstation_virtual_machine" "nodes" {
  for_each = local.nodes

  sourceid     = var.base_vm_id
  denomination = each.value.denomination
  description  = each.value.description
  path         = "D:\\Virtual Machines\\${each.value.denomination}\\${each.value.denomination}.vmx"
  processors   = each.value.processors
  memory       = each.value.memory
  state        = var.vm_state
}

data "http" "vm_ip" {
  for_each = var.vm_state == "on" ? local.nodes : {}

  url = "${var.vmrest_endpoint}/vms/${vmworkstation_virtual_machine.nodes[each.key].id}/ip"

  request_headers = {
    Authorization = "Basic ${base64encode("${var.vmrest_user}:${var.vmrest_password}")}"
  }

  retry {
    attempts     = 12
    min_delay_ms = 3000
    max_delay_ms = 5000
  }
}

locals {
  vm_ips = var.vm_state == "on" ? {
    for k, v in data.http.vm_ip : k => jsondecode(v.response_body).ip
  } : {}
}

output "db_ip" {
  value = lookup(local.vm_ips, "db", "VM is powered off")
}

output "web_ip" {
  value = lookup(local.vm_ips, "web", "VM is powered off")
}

output "web_app_url" {
  value = var.vm_state == "on" ? "http://${local.vm_ips["web"]}" : "VM is powered off"
}