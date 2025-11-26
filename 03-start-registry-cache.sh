#!/bin/bash
# 启动 Docker Hub 代理缓存仓库 registry-cache (localhost:5001)

echo "启动 Docker Hub 代理缓存仓库 (registry-cache)..."

# 停止并删除旧容器（如果存在）
docker stop registry-cache 2>/dev/null || true
docker rm registry-cache 2>/dev/null || true

# 复制配置文件到服务器目录
echo "复制配置文件..."
sudo cp config-cache-registry.yml /opt/registry/cache/config/config.yml

# 启动 registry-cache 容器
docker run -d \
  --name registry-cache \
  --restart=always \
  -p 5001:5001 \
  -v /opt/registry/cache/data:/var/lib/registry \
  -v /opt/registry/cache/config:/etc/docker/registry \
  registry:2

echo "✓ registry-cache 启动完成"
echo "  访问地址: http://localhost:5001"
echo "  数据目录: /opt/registry/cache/data"
echo "  代理目标: https://registry-1.docker.io (Docker Hub)"
echo ""
echo "验证命令："
echo "  curl http://localhost:5001/v2/_catalog"
