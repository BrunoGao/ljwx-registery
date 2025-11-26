#!/bin/bash
# 为两个 registry 启动 Web UI

echo "启动 registry Web UI..."

# ========================================
# 1. 业务仓库 UI (registry-ui)
# ========================================
echo ""
echo "启动业务仓库 UI (registry-ui)..."

# 停止并删除旧容器（如果存在）
docker stop registry-ui 2>/dev/null || true
docker rm registry-ui 2>/dev/null || true

# 启动 registry-ui 容器
docker run -d \
  --name registry-ui \
  --restart=always \
  -p 8082:80 \
  -e REGISTRY_URL=http://localhost:5000 \
  -e REGISTRY_TITLE="LJWX Private Registry" \
  -e DELETE_IMAGES=true \
  -e SHOW_CONTENT_DIGEST=true \
  -e NGINX_PROXY_PASS_URL=http://localhost:5000 \
  -e SINGLE_REGISTRY=true \
  joxit/docker-registry-ui:latest

echo "✓ registry-ui 启动完成"
echo "  访问地址: http://<服务器IP>:8082"
echo "  Registry: http://localhost:5000"

# ========================================
# 2. 缓存仓库 UI (registry-cache-ui)
# ========================================
echo ""
echo "启动缓存仓库 UI (registry-cache-ui)..."

# 停止并删除旧容器（如果存在）
docker stop registry-cache-ui 2>/dev/null || true
docker rm registry-cache-ui 2>/dev/null || true

# 启动 registry-cache-ui 容器
docker run -d \
  --name registry-cache-ui \
  --restart=always \
  -p 8083:80 \
  -e REGISTRY_URL=http://localhost:5001 \
  -e REGISTRY_TITLE="DockerHub Cache Registry" \
  -e DELETE_IMAGES=false \
  -e SHOW_CONTENT_DIGEST=true \
  -e NGINX_PROXY_PASS_URL=http://localhost:5001 \
  -e SINGLE_REGISTRY=true \
  joxit/docker-registry-ui:latest

echo "✓ registry-cache-ui 启动完成"
echo "  访问地址: http://<服务器IP>:8083"
echo "  Registry: http://localhost:5001"

# ========================================
# 总结
# ========================================
echo ""
echo "========================================="
echo "所有 UI 启动完成！"
echo "========================================="
echo "业务镜像仓库 UI: http://<服务器IP>:8082"
echo "缓存镜像仓库 UI: http://<服务器IP>:8083"
echo ""
echo "提示：将 <服务器IP> 替换为您的实际服务器 IP 地址"
