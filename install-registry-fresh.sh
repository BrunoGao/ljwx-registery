#!/bin/bash
# 全新安装脚本 - macOS Docker Registry 系统
# 简化版本，专注于可靠性

set -e

echo "========================================="
echo "本地 Docker Registry - 全新安装"
echo "========================================="
echo ""

# 步骤 1: 彻底清理
echo "步骤 1/5: 清理旧容器和数据..."
docker rm -f registry-private registry-cache registry-ui registry-cache-ui registry-ui-new 2>/dev/null || true
sleep 2
echo "✓ 清理完成"
echo ""

# 步骤 2: 创建目录
echo "步骤 2/5: 创建数据目录..."
mkdir -p ~/registry/private/data
mkdir -p ~/registry/cache/data
mkdir -p ~/registry/cache/config

# 创建缓存仓库配置
cat > ~/registry/cache/config/config.yml <<'EOF'
version: 0.1
log:
  level: info
proxy:
  remoteurl: https://registry-1.docker.io
storage:
  filesystem:
    rootdirectory: /var/lib/registry
http:
  addr: :5001
EOF

echo "✓ 目录和配置创建完成"
echo ""

# 步骤 3: 启动 registry 容器
echo "步骤 3/5: 启动 registry 容器..."

echo "  启动业务仓库 (localhost:15000)..."
docker run -d \
  --name registry-private \
  -p 15000:5000 \
  -e REGISTRY_STORAGE_DELETE_ENABLED=true \
  -v ~/registry/private/data:/var/lib/registry \
  registry:2

echo "  启动缓存仓库 (localhost:15001)..."
docker run -d \
  --name registry-cache \
  -p 15001:5001 \
  -v ~/registry/cache/data:/var/lib/registry \
  -v ~/registry/cache/config:/etc/docker/registry \
  registry:2

sleep 5
echo "✓ Registry 容器启动完成"
echo ""

# 步骤 4: 测试 registry
echo "步骤 4/5: 测试 registry API..."
if curl -sf http://localhost:15000/v2/_catalog > /dev/null; then
    echo "✓ 业务仓库 API 正常"
else
    echo "✗ 业务仓库 API 异常"
    docker logs registry-private --tail 10
    exit 1
fi

if curl -sf http://localhost:15001/v2/_catalog > /dev/null; then
    echo "✓ 缓存仓库 API 正常"
else
    echo "✗ 缓存仓库 API 异常"
    docker logs registry-cache --tail 10
    exit 1
fi
echo ""

# 步骤 5: 启动 UI (使用纯代理模式)
echo "步骤 5/5: 启动 Web UI..."

echo "  启动业务仓库 UI (localhost:8082)..."
docker run -d \
  --name registry-ui \
  -p 8082:80 \
  -e NGINX_PROXY_PASS_URL=http://registry-private:5000 \
  -e REGISTRY_TITLE="LJWX Private Registry" \
  -e DELETE_IMAGES=true \
  -e SINGLE_REGISTRY=true \
  --link registry-private:registry-private \
  joxit/docker-registry-ui:latest

echo "  启动缓存仓库 UI (localhost:8083)..."
docker run -d \
  --name registry-cache-ui \
  -p 8083:80 \
  -e NGINX_PROXY_PASS_URL=http://registry-cache:5001 \
  -e REGISTRY_TITLE="DockerHub Cache Registry" \
  -e DELETE_IMAGES=false \
  -e SINGLE_REGISTRY=true \
  --link registry-cache:registry-cache \
  joxit/docker-registry-ui:latest

sleep 5
echo "✓ Web UI 启动完成"
echo ""

# 最终验证
echo "========================================="
echo "最终状态检查"
echo "========================================="
docker ps --filter "name=registry" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" | head -10

echo ""
echo "测试 UI 代理..."
if curl -sf http://localhost:8082/v2/_catalog > /dev/null; then
    echo "✓ 业务仓库 UI 代理正常"
else
    echo "⚠ 业务仓库 UI 代理异常（可能需要等待几秒）"
fi

echo ""
echo "========================================="
echo "安装完成！"
echo "========================================="
echo ""
echo "访问地址："
echo "  业务仓库 API:  http://localhost:15000"
echo "  缓存仓库 API:  http://localhost:15001"
echo "  业务仓库 UI:   http://localhost:8082"
echo "  缓存仓库 UI:   http://localhost:8083"
echo ""
echo "远程访问（将 localhost 替换为服务器 IP）："
echo "  http://192.168.1.83:8082"
echo "  http://192.168.1.83:8083"
echo ""
echo "使用示例："
echo "  docker build -t localhost:15000/myapp:v1 ."
echo "  docker push localhost:15000/myapp:v1"
echo ""
