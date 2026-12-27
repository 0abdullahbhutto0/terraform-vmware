#!/bin/bash
set -e

DB_HOST="$1"
DB_PASSWORD="$2"
if [ -z "$DB_HOST" ] || [ -z "$DB_PASSWORD" ]; then
  echo "Error: DB_HOST and DB_PASSWORD arguments are required."
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y nginx python3-flask python3-psycopg2 cron

mkdir -p /opt/webapp

cat << EOF > /etc/webapp.env
DB_HOST=${DB_HOST}
DB_PASSWORD=${DB_PASSWORD}
EOF
chmod 600 /etc/webapp.env

cat << 'EOF' > /opt/webapp/app.py
import os
import socket
import psycopg2
from flask import Flask, render_template_string

app = Flask(__name__)
DB_HOST = os.environ["DB_HOST"]
DB_PASSWORD = os.environ["DB_PASSWORD"]

HTML_TEMPLATE = """
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Terraform Multi-Tier Infrastructure</title>
  <style>
    body { font-family: system-ui, -apple-system, sans-serif; background: #0f172a; color: #e2e8f0; margin: 40px auto; max-width: 860px; padding: 0 20px; }
    h1 { font-size: 1.5rem; border-bottom: 1px solid #334155; padding-bottom: 10px; }
    .meta { display: grid; grid-template-columns: repeat(3, 1fr); gap: 12px; margin: 20px 0; }
    .card { background: #1e293b; border: 1px solid #334155; padding: 14px; border-radius: 6px; }
    .label { font-size: 0.75rem; color: #94a3b8; text-transform: uppercase; }
    .val { font-family: monospace; font-size: 1rem; margin-top: 4px; color: #38bdf8; }
    table { width: 100%; border-collapse: collapse; margin-top: 20px; background: #1e293b; }
    th, td { border: 1px solid #334155; padding: 10px 12px; text-align: left; font-size: 0.9rem; }
    th { background: #0f172a; color: #94a3b8; }
    .err { background: #450a0a; border: 1px solid #dc2626; padding: 14px; border-radius: 6px; color: #fecaca; }
  </style>
</head>
<body>
  <h1>Terraform Provisioned Two-Tier Stack</h1>
  <div class="meta">
    <div class="card"><div class="label">Web Host</div><div class="val">{{ web_host }}</div></div>
    <div class="card"><div class="label">Database Host</div><div class="val">{{ db_host }}</div></div>
    <div class="card"><div class="label">Database Engine</div><div class="val">PostgreSQL (snadb)</div></div>
  </div>
  {% if error %}
    <div class="err"><strong>Database Connection Error:</strong> {{ error }}</div>
  {% else %}
    <table>
      <thead>
        <tr><th>ID</th><th>Hostname</th><th>Role</th><th>OS Version</th><th>Status</th><th>Provisioned At</th></tr>
      </thead>
      <tbody>
        {% for row in rows %}
        <tr>
          <td>{{ row[0] }}</td><td>{{ row[1] }}</td><td>{{ row[2] }}</td>
          <td>{{ row[3] }}</td><td>{{ row[4] }}</td><td>{{ row[5] }}</td>
        </tr>
        {% endfor %}
      </tbody>
    </table>
  {% endif %}
</body>
</html>
"""

@app.route("/")
def index():
    web_host = socket.gethostname()
    try:
        conn = psycopg2.connect(
            host=DB_HOST, dbname="snadb", user="tf_app", password=DB_PASSWORD, connect_timeout=5
        )
        cur = conn.cursor()
        cur.execute("SELECT id, hostname, role, os_version, status, provisioned_at FROM infrastructure_nodes ORDER BY id;")
        rows = cur.fetchall()
        cur.close()
        conn.close()
        return render_template_string(HTML_TEMPLATE, web_host=web_host, db_host=DB_HOST, rows=rows, error=None)
    except Exception as exc:
        return render_template_string(HTML_TEMPLATE, web_host=web_host, db_host=DB_HOST, rows=[], error=str(exc))

if __name__ == "__main__":
    app.run(host="127.0.0.1", port=5000)
EOF

cat << 'EOF' > /etc/systemd/system/webapp.service
[Unit]
Description=Terraform Demo Flask Web Application
After=network.target

[Service]
User=www-data
WorkingDirectory=/opt/webapp
EnvironmentFile=/etc/webapp.env
ExecStart=/usr/bin/python3 /opt/webapp/app.py
Restart=always

[Install]
WantedBy=multi-user.target
EOF

cat << 'EOF' > /etc/nginx/sites-available/default
server {
    listen 80 default_server;
    server_name _;

    location / {
        proxy_pass http://127.0.0.1:5000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
EOF

systemctl daemon-reload
systemctl enable --now webapp
systemctl restart webapp
nginx -t
systemctl enable --now nginx
systemctl reload nginx

# Configure 5-minute system health monitoring cron job
cat << 'EOF' > /usr/local/bin/sys_health.sh
#!/bin/bash
LOG_FILE="/var/log/sys_health.log"
echo "[$(date '+%Y-%m-%d %H:%M:%S')] host=$(hostname) uptime='$(uptime -p)' mem=$(free -h | awk '/^Mem:/ {print $3"/"$2}') disk=$(df -h / | awk 'NR==2 {print $5}')" >> "$LOG_FILE"
EOF

chmod +x /usr/local/bin/sys_health.sh
echo "*/5 * * * * root /usr/local/bin/sys_health.sh" > /etc/cron.d/sys_health
chmod 644 /etc/cron.d/sys_health
systemctl enable --now cron
/usr/local/bin/sys_health.sh