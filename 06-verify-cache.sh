#!/bin/bash
# 验证 Docker Hub 代理缓存是否生效

echo "========================================="
echo "验证 Docker Hub 代理缓存"
echo "========================================="
echo ""

# 测试镜像
TEST_IMAGE="docker.io/library/nginx:1.27"

# ========================================
# 方法 1: 使用 crictl 验证（推荐）
# ========================================
echo "方法 1: 使用 crictl 直接从 containerd 拉取镜像"
echo "测试镜像: ${TEST_IMAGE}"
echo ""

# 清理可能存在的旧镜像
echo "清理旧镜像（如果存在）..."
sudo crictl rmi ${TEST_IMAGE} 2>/dev/null || true
echo ""

# 第一次拉取：应该从 Docker Hub 拉取并缓存
echo "第一次拉取（从 Docker Hub + 缓存到本地）..."
echo "开始时间: $(date '+%Y-%m-%d %H:%M:%S')"
time sudo crictl pull ${TEST_IMAGE}
echo "结束时间: $(date '+%Y-%m-%d %H:%M:%S')"
echo ""

# 删除镜像，准备第二次测试
echo "删除镜像，准备第二次测试..."
sudo crictl rmi ${TEST_IMAGE}
echo ""

# 第二次拉取：应该从本地缓存拉取（明显更快）
echo "第二次拉取（从本地缓存）..."
echo "开始时间: $(date '+%Y-%m-%d %H:%M:%S')"
time sudo crictl pull ${TEST_IMAGE}
echo "结束时间: $(date '+%Y-%m-%d %H:%M:%S')"
echo ""

# ========================================
# 方法 2: 检查缓存仓库中的镜像
# ========================================
echo ""
echo "方法 2: 检查缓存仓库 API"
echo "查询缓存仓库中的镜像列表..."
curl -s http://localhost:5001/v2/_catalog | jq .
echo ""

# 检查 nginx 镜像的 tags
echo "查询 nginx 镜像的 tags..."
curl -s http://localhost:5001/v2/library/nginx/tags/list | jq .
echo ""

# ========================================
# 方法 3: 检查缓存数据目录
# ========================================
echo ""
echo "方法 3: 检查缓存数据目录"
echo "缓存数据目录: /opt/registry/cache/data"
sudo du -sh /opt/registry/cache/data
echo ""
echo "缓存目录内容:"
sudo ls -lh /opt/registry/cache/data
echo ""

# ========================================
# 方法 4: Web UI 验证
# ========================================
echo ""
echo "方法 4: Web UI 验证"
echo "在浏览器中访问: http://<服务器IP>:8083"
echo "您应该能看到 library/nginx 镜像出现在列表中"
echo ""

# ========================================
# 总结
# ========================================
echo ""
echo "========================================="
echo "验证完成！"
echo "========================================="
echo "预期结果："
echo "1. 第二次拉取明显比第一次快"
echo "2. API 返回包含 library/nginx"
echo "3. 缓存目录大小增加"
echo "4. Web UI 显示缓存的镜像"
echo ""
