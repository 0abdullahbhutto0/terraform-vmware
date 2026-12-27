#!/bin/bash
set -e

DB_PASSWORD="$1"
if [ -z "$DB_PASSWORD" ]; then
  echo "Error: DB_PASSWORD argument is required."
  exit 1
fi

SQL_DB_PASSWORD=$(printf "%s" "$DB_PASSWORD" | sed "s/'/''/g")

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y postgresql postgresql-contrib ufw

# Listen on all interfaces so tf-ubuntu-web can connect over VMnet8
PG_CONF=$(find /etc/postgresql -name "postgresql.conf" | head -n 1)
PG_HBA=$(find /etc/postgresql -name "pg_hba.conf" | head -n 1)

sed -i "s/^#listen_addresses = 'localhost'/listen_addresses = '*'/" "$PG_CONF"
grep -q "192.168.217.0/24" "$PG_HBA" || echo "host all all 192.168.217.0/24 scram-sha-256" >> "$PG_HBA"

systemctl enable --now postgresql
systemctl restart postgresql

# Create application user, database, and sample records idempotently
if ! su - postgres -c "psql -tAc \"SELECT 1 FROM pg_roles WHERE rolname='tf_app'\"" | grep -q 1; then
  su - postgres -c "psql -v ON_ERROR_STOP=1" << EOF
CREATE USER tf_app WITH PASSWORD '${SQL_DB_PASSWORD}';
EOF
fi
su - postgres -c "psql -tc \"SELECT 1 FROM pg_database WHERE datname='snadb'\" | grep -q 1 || psql -c \"CREATE DATABASE snadb OWNER tf_app;\""

su - postgres -c "psql -d snadb" << 'EOF'
CREATE TABLE IF NOT EXISTS infrastructure_nodes (
    id SERIAL PRIMARY KEY,
    hostname VARCHAR(64) UNIQUE NOT NULL,
    role VARCHAR(64) NOT NULL,
    os_version VARCHAR(64) NOT NULL,
    status VARCHAR(32) NOT NULL,
    provisioned_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO infrastructure_nodes (hostname, role, os_version, status)
VALUES
    ('tf-ubuntu-db', 'PostgreSQL 16 Database Server', 'Ubuntu 24.04 LTS', 'Active'),
    ('tf-ubuntu-web', 'Nginx + Flask Application Tier', 'Ubuntu 24.04 LTS', 'Active')
ON CONFLICT (hostname) DO UPDATE SET status = EXCLUDED.status;

GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO tf_app;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO tf_app;
EOF

# Allow PostgreSQL traffic from the VMnet8 subnet
ufw allow from 192.168.217.0/24 to any port 5432 proto tcp