#!/bin/bash
# 为两个 registry 启动 Web UI

echo "启动 registry Web UI..."

# 检测操作系统
if [[ "$OSTYPE" == "darwin"* ]]; then
    # macOS：使用 Docker 容器链接
    PRIVATE_URL="http://registry-private:5000"
    CACHE_URL="http://registry-cache:5001"
    LINK_PRIVATE="--link registry-private:registry-private"
    LINK_CACHE="--link registry-cache:registry-cache"
    echo "检测到 macOS，使用容器链接模式"
else
    # Linux：使用 localhost
    PRIVATE_URL="http://localhost:5000"
    CACHE_URL="http://localhost:5001"
    LINK_PRIVATE=""
    LINK_CACHE=""
    echo "检测到 Linux，使用 localhost 模式"
fi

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
  -e REGISTRY_URL=$PRIVATE_URL \
  -e REGISTRY_TITLE="LJWX Private Registry" \
  -e DELETE_IMAGES=true \
  -e SHOW_CONTENT_DIGEST=true \
  -e NGINX_PROXY_PASS_URL=$PRIVATE_URL \
  -e SINGLE_REGISTRY=true \
  $LINK_PRIVATE \
  joxit/docker-registry-ui:latest

echo "✓ registry-ui 启动完成"
echo "  访问地址: http://<服务器IP>:8082"
echo "  Registry: $PRIVATE_URL"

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
  -e REGISTRY_URL=$CACHE_URL \
  -e REGISTRY_TITLE="DockerHub Cache Registry" \
  -e DELETE_IMAGES=false \
  -e SHOW_CONTENT_DIGEST=true \
  -e NGINX_PROXY_PASS_URL=$CACHE_URL \
  -e SINGLE_REGISTRY=true \
  $LINK_CACHE \
  joxit/docker-registry-ui:latest

echo "✓ registry-cache-ui 启动完成"
echo "  访问地址: http://<服务器IP>:8083"
echo "  Registry: $CACHE_URL"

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
