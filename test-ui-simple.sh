#!/bin/bash
# 简化的测试脚本 - 逐步启动和诊断

set -x  # 显示执行的命令

echo "========================================="
echo "步骤 1: 清理旧容器"
echo "========================================="
docker rm -f registry-private registry-cache registry-ui registry-cache-ui 2>/dev/null || true
sleep 2

echo ""
echo "========================================="
echo "步骤 2: 启动 registry-private"
echo "========================================="
docker run -d \
  --name registry-private \
  --restart=always \
  -p 15000:5000 \
  -e REGISTRY_STORAGE_DELETE_ENABLED=true \
  -e REGISTRY_HTTP_ADDR=0.0.0.0:5000 \
  -v ~/registry/private/data:/var/lib/registry \
  registry:2

sleep 3
echo "检查 registry-private 状态:"
docker ps --filter "name=registry-private" --format "{{.Names}} - {{.Status}}"

echo "测试 API:"
curl -s http://localhost:15000/v2/_catalog || echo "API 无法访问"

echo ""
echo "========================================="
echo "步骤 3: 启动 registry-cache"
echo "========================================="
docker run -d \
  --name registry-cache \
  --restart=always \
  -p 15001:5001 \
  -v ~/registry/cache/data:/var/lib/registry \
  -v ~/registry/cache/config:/etc/docker/registry \
  registry:2

sleep 3
echo "检查 registry-cache 状态:"
docker ps --filter "name=registry-cache" --format "{{.Names}} - {{.Status}}"

echo ""
echo "========================================="
echo "步骤 4: 启动 registry-ui (纯代理模式)"
echo "========================================="
docker run -d \
  --name registry-ui \
  --restart=always \
  -p 8082:80 \
  -e NGINX_PROXY_PASS_URL=http://registry-private:5000 \
  -e REGISTRY_TITLE="LJWX Private Registry" \
  -e DELETE_IMAGES=true \
  -e SINGLE_REGISTRY=true \
  --link registry-private:registry-private \
  joxit/docker-registry-ui:latest

sleep 3
echo "检查 registry-ui 状态:"
docker ps --filter "name=registry-ui" --format "{{.Names}} - {{.Status}}"

echo "测试 UI 代理:"
curl -s http://localhost:8082/v2/_catalog || echo "UI 代理无法访问"

echo ""
echo "========================================="
echo "步骤 5: 启动 registry-cache-ui"
echo "========================================="
docker run -d \
  --name registry-cache-ui \
  --restart=always \
  -p 8083:80 \
  -e NGINX_PROXY_PASS_URL=http://registry-cache:5001 \
  -e REGISTRY_TITLE="DockerHub Cache Registry" \
  -e DELETE_IMAGES=false \
  -e SINGLE_REGISTRY=true \
  --link registry-cache:registry-cache \
  joxit/docker-registry-ui:latest

sleep 3
echo "检查 registry-cache-ui 状态:"
docker ps --filter "name=registry-cache-ui" --format "{{.Names}} - {{.Status}}"

echo ""
echo "========================================="
echo "最终状态"
echo "========================================="
docker ps --filter "name=registry" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

echo ""
echo "如果有容器是 'Created' 状态，查看日志:"
echo "  docker logs registry-private"
echo "  docker logs registry-ui"
