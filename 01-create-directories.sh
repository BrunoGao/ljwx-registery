#!/bin/bash
# 创建 registry 所需的目录结构

echo "创建 registry 目录结构..."

# 业务镜像仓库目录
sudo mkdir -p /opt/registry/private
sudo mkdir -p /opt/registry/private/data

# Docker Hub 缓存仓库目录
sudo mkdir -p /opt/registry/cache/data
sudo mkdir -p /opt/registry/cache/config

echo "✓ 目录结构创建完成："
echo "  /opt/registry/private/      - 业务镜像仓库"
echo "  /opt/registry/cache/        - Docker Hub 缓存仓库"

# 设置目录权限（确保 registry 容器可以写入）
sudo chmod -R 755 /opt/registry

echo "✓ 目录权限设置完成"
