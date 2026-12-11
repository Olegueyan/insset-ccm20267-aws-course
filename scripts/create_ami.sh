#!/usr/bin/env bash

set -euo pipefail

######################################################################
# Variable definition
######################################################################

AWS_REGION="us-east-1"
INSTANCE_NAME="web-ec2"
SSH_USER="ubuntu"
KEY_FILE="${KEY_FILE:-${HOME}/.ssh/vockey.pem}"
WEBSITE_TARBALL_URL="https://github.com/Lowess/restaurant-landingpage/archive/v1.0.0.tar.gz"
AMI_NAME_PREFIX="restaurant-landingpage-ubuntu26"
AMI_NAME="${AMI_NAME_PREFIX}-$(date +%Y%m%d-%H%M%S)"

export AWS_DEFAULT_REGION="${AWS_REGION}"

######################################################################
# Validate SSH key
######################################################################

if [[ ! -f "${KEY_FILE}" ]]; then
  echo "ERROR: SSH key not found at ${KEY_FILE}" >&2
  echo "Usage: KEY_FILE=/path/to/vockey.pem ./scripts/create_ami.sh" >&2
  exit 1
fi

chmod 400 "${KEY_FILE}" 2>/dev/null || true

######################################################################
# Get EC2 Instance Id and Public IP (tag Name=${INSTANCE_NAME})
######################################################################

echo "Looking up EC2 instance with tag Name=${INSTANCE_NAME}..."

EC2_INSTANCE_ID=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=${INSTANCE_NAME}" "Name=instance-state-name,Values=pending,running" \
  --query "Reservations[*].Instances[*] | [] | sort_by(@, &LaunchTime)[-1].InstanceId" \
  --output text)

if [[ -z "${EC2_INSTANCE_ID}" || "${EC2_INSTANCE_ID}" == "None" ]]; then
  echo "ERROR: No running EC2 instance found with tag Name=${INSTANCE_NAME}." >&2
  echo "Make sure you ran 'terraform apply' inside ./terraform-ec2 first." >&2
  exit 1
fi

echo "Found Instance Id: ${EC2_INSTANCE_ID}"

echo "Waiting for instance to be in running state..."
aws ec2 wait instance-running --instance-ids "${EC2_INSTANCE_ID}"

EC2_PUBLIC_IP=$(aws ec2 describe-instances \
  --instance-ids "${EC2_INSTANCE_ID}" \
  --query "Reservations[0].Instances[0].PublicIpAddress" \
  --output text)

if [[ -z "${EC2_PUBLIC_IP}" || "${EC2_PUBLIC_IP}" == "None" ]]; then
  echo "ERROR: Instance ${EC2_INSTANCE_ID} has no public IP address." >&2
  exit 1
fi

echo "Instance Public IP: ${EC2_PUBLIC_IP}"

######################################################################
# Wait for SSH to become available
######################################################################

SSH_OPTS=(
  -i "${KEY_FILE}"
  -o StrictHostKeyChecking=no
  -o UserKnownHostsFile=/dev/null
  -o BatchMode=yes
  -o ConnectTimeout=5
)

echo "Waiting for SSH on ${SSH_USER}@${EC2_PUBLIC_IP}..."
MAX_RETRIES=30
for ((i=1; i<=MAX_RETRIES; i++)); do
  if ssh "${SSH_OPTS[@]}" "${SSH_USER}@${EC2_PUBLIC_IP}" "echo 'SSH connection established'" >/dev/null 2>&1; then
    echo "SSH is ready!"
    break
  fi
  if [[ $i -eq $MAX_RETRIES ]]; then
    echo "ERROR: Timed out waiting for SSH on ${EC2_PUBLIC_IP}" >&2
    exit 1
  fi
  echo "  Attempt ${i}/${MAX_RETRIES}: SSH not ready yet, retrying in 5s..."
  sleep 5
done

######################################################################
# Install Nginx, restaurant-landingpage, and Netdata (port 19999)
######################################################################

echo "Installing Nginx, restaurant-landingpage, and Netdata on ${EC2_PUBLIC_IP}..."

ssh "${SSH_OPTS[@]}" "${SSH_USER}@${EC2_PUBLIC_IP}" "WEBSITE_TARBALL_URL='${WEBSITE_TARBALL_URL}' bash -s" << 'EOF'
set -euo pipefail

echo "[EC2] Updating apt cache and installing nginx..."
sudo apt-get update -y
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y nginx curl tar

echo "[EC2] Configuring Nginx to listen on port 8080..."
sudo sed -i 's/listen 80 default_server;/listen 8080 default_server;/g' /etc/nginx/sites-enabled/default
sudo sed -i 's/listen \[::\]:80 default_server;/listen [::]:8080 default_server;/g' /etc/nginx/sites-enabled/default

echo "[EC2] Downloading and extracting restaurant-landingpage..."
sudo rm -rf /var/www/html/*
curl -fsSL "${WEBSITE_TARBALL_URL}" -o /tmp/web.tar.gz
sudo tar xzf /tmp/web.tar.gz --strip-components=1 -C /var/www/html
rm -f /tmp/web.tar.gz

echo "[EC2] Validating Nginx configuration and restarting service..."
sudo nginx -t
sudo systemctl enable nginx
sudo systemctl restart nginx
sudo systemctl is-active --quiet nginx

echo "[EC2] Installing Netdata monitoring agent (port 19999)..."
if ! systemctl list-unit-files | grep -q '^netdata\.service'; then
  sudo mkdir -p /var/tmp/netdata-tmp
  curl -fsSL https://get.netdata.cloud/kickstart.sh -o /var/tmp/netdata-kickstart.sh
  sudo TMPDIR=/var/tmp/netdata-tmp sh /var/tmp/netdata-kickstart.sh --non-interactive --dont-wait --disable-telemetry --static-only
  sudo rm -rf /var/tmp/netdata-tmp /var/tmp/netdata-kickstart.sh
fi

# Ensure Netdata binds on all interfaces (0.0.0.0:19999) for ALB health checks and dashboard access
NETDATA_CONF=""
if [[ -d /opt/netdata/etc/netdata ]]; then
  NETDATA_CONF="/opt/netdata/etc/netdata/netdata.conf"
elif [[ -d /etc/netdata ]]; then
  NETDATA_CONF="/etc/netdata/netdata.conf"
fi

if [[ -n "${NETDATA_CONF}" ]]; then
  sudo tee "${NETDATA_CONF}" >/dev/null << 'NDCONF'
[web]
    bind to = *
    default port = 19999
NDCONF
fi

sudo systemctl enable netdata
sudo systemctl restart netdata
sudo systemctl is-active --quiet netdata

echo "[EC2] Verifying local HTTP response on port 8080 (Nginx)..."
curl -fsSI http://127.0.0.1:8080 | head -n 5

echo "[EC2] Verifying local HTTP GET response on port 19999 (Netdata)..."
for i in $(seq 1 15); do
  if curl -fsS http://127.0.0.1:19999/api/v1/info >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
curl -fsS -D - -o /dev/nullfsS -D - -o /dev/null http://127.0.0.1:19999/api/v1/info | head -n 5
ss -tlnp | grep -E ':(8080|19999)\b' || true
EOF

echo "Verifying external HTTP access on http://${EC2_PUBLIC_IP}:8080 ..."
HTTP_STATUS=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 "http://${EC2_PUBLIC_IP}:8080")
if [[ "${HTTP_STATUS}" != "200" ]]; then
  echo "ERROR: Expected HTTP 200 from http://${EC2_PUBLIC_IP}:8080, got ${HTTP_STATUS}" >&2
  exit 1
fi
echo "Website is live and responding with HTTP ${HTTP_STATUS} at http://${EC2_PUBLIC_IP}:8080 !"

######################################################################
# Create AMI from the configured EC2 instance
######################################################################

echo "Creating AMI '${AMI_NAME}' from instance ${EC2_INSTANCE_ID}..."

AMI_ID=$(aws ec2 create-image \
  --instance-id "${EC2_INSTANCE_ID}" \
  --name "${AMI_NAME}" \
  --description "Ubuntu 26.04 LTS with Nginx (port 8080), Lowess/restaurant-landingpage, and Netdata (port 19999)" \
  --tag-specifications "ResourceType=image,Tags=[{Key=Name,Value=${AMI_NAME}},{Key=App,Value=restaurant-landingpage},{Key=Monitoring,Value=netdata}]" \
  --query "ImageId" \
  --output text)

echo "AMI creation started: ${AMI_ID}"
echo "Waiting for AMI ${AMI_ID} to become available (this may take a few minutes)..."

aws ec2 wait image-available --image-ids "${AMI_ID}"

AMI_INFO=$(aws ec2 describe-images \
  --image-ids "${AMI_ID}" \
  --query "Images[0].{ImageId:ImageId,Name:Name,State:State,CreationDate:CreationDate,Architecture:Architecture}" \
  --output json)

echo "AMI is ready! Details:"
echo "${AMI_INFO}"
echo "Website URL: http://${EC2_PUBLIC_IP}:8080"
