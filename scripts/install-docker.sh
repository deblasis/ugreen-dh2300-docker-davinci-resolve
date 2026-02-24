#!/bin/bash
set -e

DOCKER_VERSION="27.5.1"
COMPOSE_VERSION="v2.32.4"

echo "=== Downloading Docker ${DOCKER_VERSION} static binaries (arm64) ==="
cd /tmp
curl -fsSL "https://download.docker.com/linux/static/stable/aarch64/docker-${DOCKER_VERSION}.tgz" -o docker.tgz
tar xzf docker.tgz

echo "=== Installing Docker binaries ==="
cp docker/* /usr/bin/
rm -rf docker docker.tgz

echo "=== Downloading Docker Compose ${COMPOSE_VERSION} ==="
mkdir -p /usr/local/lib/docker/cli-plugins
curl -fsSL "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-linux-aarch64" -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

echo "=== Creating docker group ==="
groupadd -f docker

echo "=== Creating systemd services ==="
cat > /etc/systemd/system/docker.service << 'EOF'
[Unit]
Description=Docker Application Container Engine
After=network-online.target
Wants=network-online.target

[Service]
Type=notify
ExecStart=/usr/bin/dockerd
ExecReload=/bin/kill -s HUP $MAINPID
Restart=always
RestartSec=10s
LimitNOFILE=infinity
LimitNPROC=infinity
LimitCORE=infinity
TimeoutStartSec=0
Delegate=yes
KillMode=process
OOMScoreAdjust=-500

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/containerd.service << 'EOF'
[Unit]
Description=containerd container runtime
After=network.target

[Service]
ExecStart=/usr/bin/containerd
Restart=always
RestartSec=5
Delegate=yes
KillMode=process
OOMScoreAdjust=-999
LimitNOFILE=1048576
LimitNPROC=infinity
LimitCORE=infinity

[Install]
WantedBy=multi-user.target
EOF

echo "=== Starting Docker ==="
systemctl daemon-reload
systemctl enable containerd docker
systemctl start containerd
systemctl start docker

echo "=== Verifying ==="
docker --version
docker compose version
echo "=== Docker installed successfully ==="
echo ""
echo "Don't forget to add your user to the docker group:"
echo "  sudo usermod -aG docker <your-user>"
