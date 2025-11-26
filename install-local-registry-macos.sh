#!/bin/bash
# macOS 优化版本 - 本地 Docker Registry 系统安装
# 适用于 macOS + OrbStack/Docker Desktop

set -e  # 遇到错误立即退出

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

print_info() {
    echo -e "${BLUE}ℹ ${NC}$1"
}

print_success() {
    echo -e "${GREEN}✓${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
}

print_error() {
    echo -e "${RED}✗${NC} $1"
}

print_header() {
    echo ""
    echo "========================================="
    echo "$1"
    echo "========================================="
}

# 检查 Docker 是否安装
check_docker() {
    print_info "检查 Docker 是否安装..."
    if ! command -v docker &> /dev/null; then
        print_error "Docker 未安装，请先安装 Docker Desktop 或 OrbStack"
        exit 1
    fi
    print_success "Docker 已安装"
}

# 创建目录结构（macOS 使用用户目录避免 sudo）
create_directories() {
    print_header "步骤 1: 创建目录结构"

    # 在用户目录下创建
    mkdir -p ~/registry/private/data
    mkdir -p ~/registry/cache/data
    mkdir -p ~/registry/cache/config

    print_success "目录结构创建完成"
    echo "  ~/registry/private/      - 业务镜像仓库"
    echo "  ~/registry/cache/        - Docker Hub 缓存仓库"
}

# 创建配置文件
create_config_files() {
    print_header "步骤 2: 创建配置文件"

    # 缓存仓库配置
    print_info "创建缓存仓库配置..."
    cat > ~/registry/cache/config/config.yml <<EOF
version: 0.1
log:
  level: info
  formatter: text
proxy:
  remoteurl: https://registry-1.docker.io
  username: ""
  password: ""
storage:
  filesystem:
    rootdirectory: /var/lib/registry
  delete:
    enabled: false
http:
  addr: :5001
  headers:
    X-Content-Type-Options: [nosniff]
health:
  storagedriver:
    enabled: true
    interval: 10s
    threshold: 3
EOF
    print_success "缓存仓库配置创建完成"
}

# 启动 registry 容器
start_registries() {
    print_header "步骤 3: 启动 Registry 容器"

    # 停止并删除旧容器
    print_info "清理旧容器..."
    docker stop registry-private registry-cache 2>/dev/null || true
    docker rm registry-private registry-cache 2>/dev/null || true

    # 启动业务仓库（macOS 端口 5000 被 AirPlay 占用，使用 15000）
    print_info "启动业务仓库 (registry-private)..."
    docker run -d \
        --name registry-private \
        --restart=always \
        -p 15000:5000 \
        -e REGISTRY_STORAGE_DELETE_ENABLED=true \
        -e REGISTRY_HTTP_ADDR=0.0.0.0:5000 \
        -v ~/registry/private/data:/var/lib/registry \
        registry:2
    print_success "registry-private 启动完成 (http://localhost:15000)"

    # 启动缓存仓库（使用 15001 避免与其他服务冲突）
    print_info "启动缓存仓库 (registry-cache)..."
    docker run -d \
        --name registry-cache \
        --restart=always \
        -p 15001:5001 \
        -v ~/registry/cache/data:/var/lib/registry \
        -v ~/registry/cache/config:/etc/docker/registry \
        registry:2
    print_success "registry-cache 启动完成 (http://localhost:15001)"

    # 等待容器启动
    sleep 3
}

# 启动 Web UI
start_web_ui() {
    print_header "步骤 4: 启动 Web UI"

    # 停止并删除旧容器
    print_info "清理旧 UI 容器..."
    docker stop registry-ui registry-cache-ui 2>/dev/null || true
    docker rm registry-ui registry-cache-ui 2>/dev/null || true

    # 启动业务仓库 UI（使用代理模式避免 CORS 问题）
    print_info "启动业务仓库 UI..."
    docker run -d \
        --name registry-ui \
        --restart=always \
        -p 8082:80 \
        -e REGISTRY_URL=http://registry-private:5000 \
        -e REGISTRY_TITLE="LJWX Private Registry" \
        -e DELETE_IMAGES=true \
        -e SHOW_CONTENT_DIGEST=true \
        -e NGINX_PROXY_PASS_URL=http://registry-private:5000 \
        -e SINGLE_REGISTRY=true \
        --link registry-private:registry-private \
        joxit/docker-registry-ui:latest
    print_success "业务仓库 UI 启动完成"

    # 启动缓存仓库 UI（使用代理模式避免 CORS 问题）
    print_info "启动缓存仓库 UI..."
    docker run -d \
        --name registry-cache-ui \
        --restart=always \
        -p 8083:80 \
        -e REGISTRY_URL=http://registry-cache:5001 \
        -e REGISTRY_TITLE="DockerHub Cache Registry" \
        -e DELETE_IMAGES=false \
        -e SHOW_CONTENT_DIGEST=true \
        -e NGINX_PROXY_PASS_URL=http://registry-cache:5001 \
        -e SINGLE_REGISTRY=true \
        --link registry-cache:registry-cache \
        joxit/docker-registry-ui:latest
    print_success "缓存仓库 UI 启动完成"

    # 等待 UI 启动
    sleep 3
}

# 验证安装
verify_installation() {
    print_header "步骤 5: 验证安装"

    print_info "检查容器状态..."
    docker ps --filter "name=registry" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
    echo ""

    print_info "测试 registry API..."
    if curl -s http://localhost:15000/v2/_catalog > /dev/null; then
        print_success "业务仓库 API 正常"
    else
        print_error "业务仓库 API 异常"
    fi

    if curl -s http://localhost:15001/v2/_catalog > /dev/null; then
        print_success "缓存仓库 API 正常"
    else
        print_error "缓存仓库 API 异常"
    fi
}

# 打印使用说明
print_usage() {
    print_header "安装完成！"

    echo ""
    print_success "所有服务已启动完成！"
    echo ""
    echo "========================================="
    echo "访问地址："
    echo "========================================="
    echo "业务镜像仓库 API:  http://localhost:15000"
    echo "缓存镜像仓库 API:  http://localhost:15001"
    echo ""
    echo "业务仓库 Web UI:   http://localhost:8082"
    echo "缓存仓库 Web UI:   http://localhost:8083"
    echo ""
    echo "========================================="
    echo "使用示例："
    echo "========================================="
    echo ""
    echo "1. 构建并推送业务镜像："
    echo "   docker build -t localhost:15000/ljwx/myapp:dev ."
    echo "   docker push localhost:15000/ljwx/myapp:dev"
    echo ""
    echo "2. 拉取并验证："
    echo "   docker pull localhost:15000/ljwx/myapp:dev"
    echo ""
    echo "3. 测试缓存功能："
    echo "   注意：macOS Docker Desktop 的缓存机制与 Linux 不同"
    echo "   直接使用 docker pull 不会走本地缓存仓库"
    echo "   缓存功能主要用于 Linux 服务器 + containerd 环境"
    echo ""
    echo "========================================="
    echo "数据目录："
    echo "========================================="
    echo "业务镜像: ~/registry/private/data"
    echo "缓存镜像: ~/registry/cache/data"
    echo ""
    echo "========================================="
    echo "注意事项："
    echo "========================================="
    echo "• 这是 macOS 优化版本，数据存储在用户目录"
    echo "• containerd 配置不适用于 macOS（Docker Desktop 使用不同机制）"
    echo "• 如需部署到 Linux 服务器，请使用 install-local-registry.sh"
    echo ""
    echo "详细文档请参考: DEV-REGISTRY-SETUP.md"
    echo ""
}

# ========================================
# 主函数
# ========================================
main() {
    print_header "本地 Docker Registry 系统安装 (macOS 版本)"
    echo "安装内容："
    echo "  - 业务私有镜像仓库 (localhost:15000)"
    echo "  - Docker Hub 代理缓存 (localhost:15001)"
    echo "  - Web UI (8082, 8083)"
    echo ""
    echo "注意：macOS 端口 5000/5001 被系统占用，使用 15000/15001"
    echo "数据目录: ~/registry/"
    echo ""

    # 执行安装步骤
    check_docker
    create_directories
    create_config_files
    start_registries
    start_web_ui
    verify_installation
    print_usage
}

# 运行主函数
main
