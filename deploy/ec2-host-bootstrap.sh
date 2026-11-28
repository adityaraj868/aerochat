#!/bin/bash
set -Eeuo pipefail
exec > >(tee /var/log/aerochat-bootstrap.log) 2>&1
export AWS_DEFAULT_REGION=ap-south-1
site_ip='${PublicAddress}'
pool='ap-south-1_Zja4qKe2w'
client='5qbdo76hrruo7kel9o1pslsnf'

dnf install -y python3.11 python3.11-pip nginx
useradd --system --shell /sbin/nologin aerochat
install -d -m 0755 /opt/aerochat
cd /opt/aerochat
aws s3 cp 's3://cf-templates-10fjl43jzu4cx-ap-south-1/2026-11-27T185529.816Zx14-template.json' /tmp/aerochat-source.json
python3.11 - <<'PY'
import base64, io, json, tarfile
from pathlib import Path

template = json.loads(Path("/tmp/aerochat-source.json").read_text())
buildspec = json.loads(template["Resources"]["BuildProject"]["Properties"]["Source"]["BuildSpec"])
bundle = base64.b64decode(buildspec["phases"]["pre_build"]["commands"][0].split('"')[3])
expected = {"Dockerfile", "requirements.txt", "main.py", "config.py", "auth.py",
            "aws_services.py", "connection_manager.py", "handler_messages.py", "client.html"}
with tarfile.open(fileobj=io.BytesIO(bundle), mode="r:gz") as archive:
    files = archive.getmembers()
    if {f.name for f in files} != expected or not all(f.isfile() for f in files):
        raise ValueError("Unexpected source bundle contents")
    for f in files:
        Path(f.name).write_bytes(archive.extractfile(f).read())
PY

python3.11 -m venv /opt/aerochat/venv
/opt/aerochat/venv/bin/pip install --disable-pip-version-check -r requirements.txt
python3.11 -m venv /opt/aerochat/certbot
/opt/aerochat/certbot/bin/pip install --disable-pip-version-check 'certbot==5.4.0'
client_secret="$(aws cognito-idp describe-user-pool-client --user-pool-id "$pool" --client-id "$client" --query UserPoolClient.ClientSecret --output text)"
test -n "$client_secret" && test "$client_secret" != None
umask 077
cat > /etc/aerochat.env <<ENV
COGNITO_REGION=ap-south-1
COGNITO_USER_POOL_ID=$pool
COGNITO_APP_CLIENT_ID=$client
COGNITO_APP_CLIENT_SECRET=$client_secret
S3_BUCKET_NAME=aerochat-demo-attachments-o0gacy0hrzir
SECRET_KEY=$(python3.11 -c 'import secrets; print(secrets.token_hex(32))')
COOKIE_SECURE=true
ENV
unset client_secret
umask 022

cat > /etc/systemd/system/aerochat.service <<'UNIT'
[Unit]
Description=Aerochat
After=network-online.target
Wants=network-online.target

[Service]
User=aerochat
WorkingDirectory=/opt/aerochat
EnvironmentFile=/etc/aerochat.env
ExecStart=/opt/aerochat/venv/bin/uvicorn main:app --host 127.0.0.1 --port 8000 --proxy-headers --forwarded-allow-ips=127.0.0.1
Restart=on-failure
NoNewPrivileges=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable --now aerochat.service
token="$(curl -fsS -X PUT -H 'X-aws-ec2-metadata-token-ttl-seconds: 600' http://169.254.169.254/latest/api/token)"
for attempt in $(seq 1 60); do
    observed_ip="$(curl -fsS -H "X-aws-ec2-metadata-token: $token" http://169.254.169.254/latest/meta-data/public-ipv4 || true)"
    if [ "$observed_ip" = "$site_ip" ]; then break; fi
    sleep 5
done
test "$observed_ip" = "$site_ip"

/opt/aerochat/certbot/bin/certbot certonly --standalone --preferred-profile shortlived \
  --ip-address "$site_ip" --cert-name aerochat --non-interactive --agree-tos --register-unsafely-without-email

cat > /etc/nginx/conf.d/aerochat.conf <<NGINX
map \$http_upgrade \$aerochat_connection {
    default upgrade;
    '' close;
}
server {
    listen 443 ssl;
    server_name $site_ip;
    ssl_certificate /etc/letsencrypt/live/aerochat/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/aerochat/privkey.pem;
    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_http_version 1.1;
        proxy_set_header Host $site_ip;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-For \$remote_addr;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$aerochat_connection;
        proxy_read_timeout 1h;
    }
}
NGINX

# Leave port 80 free for standalone ACME renewals.
if grep -Eq '^[[:space:]]*listen[[:space:]]+80([[:space:];]|$)' /etc/nginx/nginx.conf; then
    sed -i -E 's/(listen[[:space:]]+)80([[:space:];])/\18080\2/; s/(listen[[:space:]]+\[::\]:)80([[:space:];])/\18080\2/' /etc/nginx/nginx.conf
fi
nginx -t
systemctl enable --now nginx
cat > /etc/systemd/system/aerochat-cert-renew.service <<'UNIT'
[Unit]
Description=Renew the Aerochat HTTPS certificate

[Service]
Type=oneshot
ExecStart=/opt/aerochat/certbot/bin/certbot renew --quiet --deploy-hook "systemctl reload nginx"
UNIT
cat > /etc/systemd/system/aerochat-cert-renew.timer <<'UNIT'
[Unit]
Description=Check the Aerochat TLS certificate twice daily

[Timer]
OnCalendar=*-*-* 00,12:00:00
Persistent=true

[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now aerochat-cert-renew.timer
echo 'Aerochat bootstrap complete.'
