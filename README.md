# Terraform + VMware Workstation Sandbox

A lightweight sandbox environment for learning and experimenting with **Terraform** locally on **VMware Workstation**.

It clones a base Ubuntu VM into a small **two-tier stack** (a PostgreSQL database VM and an Nginx + Flask web VM), discovers their DHCP IP addresses over VMware's local REST API (`vmrest`), and configures both machines automatically over SSH.

> **Note:** This repo is intended for local testing and learning—not production deployments.

## Architecture

```text
Host Machine (Terraform + VMware vmrest API on 127.0.0.1:8697)
        │
        ├──► clones base VM ──► tf-ubuntu-db  (2 vCPU, 2048 MB RAM)
        │                         └─ setup_db.sh  ──► PostgreSQL :5432 (snadb)
        │
        └──► clones base VM ──► tf-ubuntu-web (2 vCPU, 2048 MB RAM)
                                  └─ setup_web.sh ──► Nginx :80 ──► Flask :5000
                                                       │              └─ queries snadb
                                                       └─ /etc/cron.d/sys_health (every 5 min)
```

## Project Structure

```text
.
├── main.tf                   # Providers, VM clones (for_each), IP lookup, outputs
├── variables.tf              # Input variable definitions
├── post_provision.tf         # Uploads and runs setup scripts over SSH (terraform_data)
├── setup_db.sh               # Installs & configures PostgreSQL, DB user, schema, seed data
├── setup_web.sh              # Installs & configures Flask, systemd unit, Nginx, cron job
├── terraform.tfvars.example  # Sample variable file (copy to terraform.tfvars)
├── .terraform.lock.hcl       # Locked provider plugin versions
└── .gitignore                # Excludes state files, *.tfvars, .terraform/, etc.
```

## Prerequisites

- **Terraform** (tested with `v1.17.2`)
- **VMware Workstation** with the local REST API (`vmrest`) configured and running on `http://127.0.0.1:8697/api`
- A **base Ubuntu VM** (e.g., `ubuntu-base`) that already has:
  - **OpenSSH server** enabled (with password authentication for the SSH user)
  - **VMware Tools** (`open-vm-tools`) installed so `vmrest` can report its guest IP
  - **sudo** privileges for the SSH user
- The base VM's **VMware Workstation ID** (available via the `vmrest` `/api/vms` endpoint)

## Quick Start

1. **Create your local variable file** from the template:
   ```powershell
   Copy-Item terraform.tfvars.example terraform.tfvars
   ```
   Fill in your `vmrest_user`, `vmrest_password`, `base_vm_id`, `ssh_user`, `ssh_password`, and a `db_password`. (`terraform.tfvars` is ignored by Git.)

2. **Initialize Terraform** (downloads `elsudano/vmworkstation` and `hashicorp/http`):
   ```powershell
   terraform init
   ```

3. **Preview the plan**:
   ```powershell
   terraform plan
   ```

4. **Spin up the sandbox**:
   ```powershell
   terraform apply
   ```
   When it finishes, Terraform prints `db_ip`, `web_ip`, and `web_app_url`. Open `http://<web_ip>` in your browser to see the Flask dashboard pulling rows from PostgreSQL.

5. **Tear it down when done**:
   ```powershell
   terraform destroy
   ```

### Powering VMs Off Without Destroying
You can pass `vm_state = "off"` to stop the VMs while keeping them in Terraform state:
```powershell
terraform apply -var="vm_state=off"
```

## Input Variables

| Variable | Type | Default | Sensitive | Description |
| :--- | :--- | :--- | :---: | :--- |
| `vmrest_endpoint` | `string` | `"http://127.0.0.1:8697/api"` | No | URL of the local VMware `vmrest` API |
| `vmrest_user` | `string` | *(required)* | No | Username for `vmrest` Basic Auth |
| `vmrest_password` | `string` | *(required)* | Yes | Password for `vmrest` Basic Auth |
| `base_vm_id` | `string` | *(required)* | No | VMware Workstation ID of the base Ubuntu VM |
| `ssh_user` | `string` | *(required)* | No | SSH username on the cloned VMs |
| `ssh_password` | `string` | *(required)* | Yes | SSH password on the cloned VMs |
| `db_password` | `string` | *(required)* | Yes | Password for the PostgreSQL `tf_app` user |
| `vm_state` | `string` | `"on"` | No | Desired VM power state (`"on"` or `"off"`) |

## Outputs

| Output | Description |
| :--- | :--- |
| `db_ip` | DHCP IP address of `tf-ubuntu-db` (or `"VM is powered off"`) |
| `web_ip` | DHCP IP address of `tf-ubuntu-web` (or `"VM is powered off"`) |
| `web_app_url` | `http://<web_ip>` (or `"VM is powered off"`) |

## Notes & Things You May Want to Tweak

- **VM storage path ([main.tf](main.tf)):** Cloned VMs are written to `D:\Virtual Machines\<name>\<name>.vmx`. Adjust `path` if your VMs live somewhere else.
- **VMnet8 subnet ([setup_db.sh](setup_db.sh)):** PostgreSQL `pg_hba.conf` and the `ufw allow` rule allow connections from `192.168.217.0/24`. Update that CIDR if your VMware VMnet8 NAT subnet is different.
- **Firewall (`ufw`):** `setup_db.sh` adds an allow rule for TCP port `5432` in case UFW is enabled on your base image, but does not run `ufw enable` itself.
- **Seed data label:** `setup_db.sh` inserts `'Ubuntu 24.04 LTS'` as static display text into the `infrastructure_nodes` table.
- **Health check logs:** On `tf-ubuntu-web`, `/usr/local/bin/sys_health.sh` runs every 5 minutes via `/etc/cron.d/sys_health` and appends metrics to `/var/log/sys_health.log`.
- **Web app runtime:** Nginx proxies port `80` to Flask's built-in development server on `127.0.0.1:5000` (managed by `webapp.service` with credentials stored in `/etc/webapp.env`, mode `600`). Swap in a WSGI server like Gunicorn for anything beyond sandbox use.
- **Password quoting:** Avoid single quotes (`'`) in `ssh_password` and `db_password` since `post_provision.tf` passes them inside single-quoted shell commands.
