resource "terraform_data" "configure_db" {
  count = var.vm_state == "on" ? 1 : 0

  triggers_replace = [
    vmworkstation_virtual_machine.nodes["db"].id,
    local.vm_ips["db"]
  ]

  connection {
    type     = "ssh"
    host     = local.vm_ips["db"]
    user     = var.ssh_user
    password = var.ssh_password
    timeout  = "2m"
  }

  provisioner "file" {
    source      = "${path.module}/setup_db.sh"
    destination = "/tmp/setup_db.sh"
  }

  provisioner "remote-exec" {
    inline = [
      "sed -i 's/\\r$//' /tmp/setup_db.sh",
      "echo '${var.ssh_password}' | sudo -S bash /tmp/setup_db.sh '${var.db_password}'"
    ]
  }
}

resource "terraform_data" "configure_web" {
  count      = var.vm_state == "on" ? 1 : 0
  depends_on = [terraform_data.configure_db]

  triggers_replace = [
    vmworkstation_virtual_machine.nodes["web"].id,
    local.vm_ips["web"],
    local.vm_ips["db"]
  ]

  connection {
    type     = "ssh"
    host     = local.vm_ips["web"]
    user     = var.ssh_user
    password = var.ssh_password
    timeout  = "2m"
  }

  provisioner "file" {
    source      = "${path.module}/setup_web.sh"
    destination = "/tmp/setup_web.sh"
  }

  provisioner "remote-exec" {
    inline = [
      "sed -i 's/\\r$//' /tmp/setup_web.sh",
      "echo '${var.ssh_password}' | sudo -S bash /tmp/setup_web.sh '${local.vm_ips["db"]}' '${var.db_password}'"
    ]
  }
}