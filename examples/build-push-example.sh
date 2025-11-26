#!/bin/bash
# 业务镜像 build 和 push 示例

# ========================================
# 示例项目：stock-recommender
# ========================================

PROJECT_NAME="stock-recommender"
REGISTRY="localhost:5000"
NAMESPACE="ljwx"
TAG="dev"

IMAGE_NAME="${REGISTRY}/${NAMESPACE}/${PROJECT_NAME}:${TAG}"

echo "========================================="
echo "业务镜像构建与推送示例"
echo "========================================="
echo "项目: ${PROJECT_NAME}"
echo "镜像: ${IMAGE_NAME}"
echo ""

# ========================================
# 1. 构建镜像
# ========================================
echo "步骤 1: 构建 Docker 镜像..."
docker build -t ${IMAGE_NAME} .

if [ $? -ne 0 ]; then
    echo "❌ 镜像构建失败"
    exit 1
fi

echo "✓ 镜像构建成功: ${IMAGE_NAME}"
echo ""

# ========================================
# 2. 推送到私有仓库
# ========================================
echo "步骤 2: 推送镜像到私有仓库..."
docker push ${IMAGE_NAME}

if [ $? -ne 0 ]; then
    echo "❌ 镜像推送失败"
    exit 1
fi

echo "✓ 镜像推送成功"
echo ""

# ========================================
# 3. 验证镜像
# ========================================
echo "步骤 3: 验证镜像..."
curl -s http://${REGISTRY}/v2/${NAMESPACE}/${PROJECT_NAME}/tags/list | jq .

echo ""
echo "========================================="
echo "完成！镜像已推送到私有仓库"
echo "========================================="
echo "查看镜像: http://<服务器IP>:8082"
echo "在 k8s 中使用: ${IMAGE_NAME}"
echo ""
