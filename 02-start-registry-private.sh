#!/bin/bash
# 启动业务私有镜像仓库 registry-private (localhost:5000)

echo "启动业务私有镜像仓库 (registry-private)..."

# 停止并删除旧容器（如果存在）
docker stop registry-private 2>/dev/null || true
docker rm registry-private 2>/dev/null || true

# 启动 registry-private 容器（使用环境变量配置，更兼容 macOS）
docker run -d \
  --name registry-private \
  --restart=always \
  -p 5000:5000 \
  -e REGISTRY_STORAGE_DELETE_ENABLED=true \
  -e REGISTRY_HTTP_ADDR=0.0.0.0:5000 \
  -v /opt/registry/private/data:/var/lib/registry \
  registry:2

echo "✓ registry-private 启动完成"
echo "  访问地址: http://localhost:5000"
echo "  数据目录: /opt/registry/private/data"
echo "  删除功能: 已启用 (通过环境变量)"
echo ""
echo "验证命令："
echo "  curl http://localhost:5000/v2/_catalog"
