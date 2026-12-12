#!/bin/bash
apt-get update -y
apt-get install -y docker.io
systemctl enable --now docker
docker run -d --restart always --name app -p ${public_port}:${container_port} ${image}
