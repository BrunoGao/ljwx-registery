#!/bin/bash
# 一键安装本地 Docker Registry 系统
# 包括：业务私有仓库 + Docker Hub 缓存 + Web UI

set -e  # 遇到错误立即退出

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 打印带颜色的消息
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

# 检查是否为 root 用户
check_root() {
    if [ "$EUID" -eq 0 ]; then
        print_warning "请不要以 root 用户运行此脚本，脚本会在需要时使用 sudo"
        exit 1
    fi
}

# 检查 Docker 是否安装
check_docker() {
    print_info "检查 Docker 是否安装..."
    if ! command -v docker &> /dev/null; then
        print_error "Docker 未安装，请先安装 Docker"
        exit 1
    fi
    print_success "Docker 已安装"
}

# 检查 containerd 是否存在
check_containerd() {
    print_info "检查 containerd 是否安装..."
    if command -v containerd &> /dev/null; then
        CONTAINERD_INSTALLED=true
        print_success "containerd 已安装"
    else
        CONTAINERD_INSTALLED=false
        print_warning "containerd 未安装，跳过 containerd 配置"
    fi
}

# 创建目录结构
create_directories() {
    print_header "步骤 1: 创建目录结构"

    sudo mkdir -p /opt/registry/private/data
    sudo mkdir -p /opt/registry/cache/data
    sudo mkdir -p /opt/registry/cache/config
    sudo chmod -R 755 /opt/registry

    print_success "目录结构创建完成"
    echo "  /opt/registry/private/      - 业务镜像仓库"
    echo "  /opt/registry/cache/        - Docker Hub 缓存仓库"
}

# 创建配置文件
create_config_files() {
    print_header "步骤 2: 创建配置文件"

    # 业务仓库配置
    print_info "创建业务仓库配置..."
    sudo tee /opt/registry/private/config.yml > /dev/null <<EOF
version: 0.1
log:
  level: info
  formatter: text
storage:
  filesystem:
    rootdirectory: /var/lib/registry
  delete:
    enabled: true
http:
  addr: :5000
  headers:
    X-Content-Type-Options: [nosniff]
health:
  storagedriver:
    enabled: true
    interval: 10s
    threshold: 3
EOF
    print_success "业务仓库配置创建完成"

    # 缓存仓库配置
    print_info "创建缓存仓库配置..."
    sudo tee /opt/registry/cache/config/config.yml > /dev/null <<EOF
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

    # 启动业务仓库（使用环境变量配置，更兼容 macOS）
    print_info "启动业务仓库 (registry-private)..."
    docker run -d \
        --name registry-private \
        --restart=always \
        -p 5000:5000 \
        -e REGISTRY_STORAGE_DELETE_ENABLED=true \
        -e REGISTRY_HTTP_ADDR=0.0.0.0:5000 \
        -v /opt/registry/private/data:/var/lib/registry \
        registry:2
    print_success "registry-private 启动完成 (http://localhost:5000)"

    # 启动缓存仓库（使用挂载配置目录的方式）
    print_info "启动缓存仓库 (registry-cache)..."
    docker run -d \
        --name registry-cache \
        --restart=always \
        -p 5001:5001 \
        -v /opt/registry/cache/data:/var/lib/registry \
        -v /opt/registry/cache/config:/etc/docker/registry \
        registry:2
    print_success "registry-cache 启动完成 (http://localhost:5001)"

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

    # 启动业务仓库 UI
    print_info "启动业务仓库 UI..."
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
    print_success "业务仓库 UI 启动完成"

    # 启动缓存仓库 UI
    print_info "启动缓存仓库 UI..."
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
    print_success "缓存仓库 UI 启动完成"

    # 等待 UI 启动
    sleep 3
}

# 配置 containerd
configure_containerd() {
    if [ "$CONTAINERD_INSTALLED" = false ]; then
        return
    fi

    print_header "步骤 5: 配置 containerd (需要手动操作)"

    print_warning "请手动编辑 /etc/containerd/config.toml 添加以下配置："
    echo ""
    cat <<'EOF'
[plugins."io.containerd.grpc.v1.cri".registry]
  [plugins."io.containerd.grpc.v1.cri".registry.mirrors]
    [plugins."io.containerd.grpc.v1.cri".registry.mirrors."localhost:5000"]
      endpoint = ["http://localhost:5000"]

    [plugins."io.containerd.grpc.v1.cri".registry.mirrors."docker.io"]
      endpoint = ["http://localhost:5001"]

  [plugins."io.containerd.grpc.v1.cri".registry.configs]
    [plugins."io.containerd.grpc.v1.cri".registry.configs."localhost:5000".tls]
      insecure_skip_verify = true

    [plugins."io.containerd.grpc.v1.cri".registry.configs."localhost:5001".tls]
      insecure_skip_verify = true
EOF
    echo ""
    print_info "配置完成后，重启 containerd 和 kubelet："
    echo "  sudo systemctl restart containerd"
    echo "  sudo systemctl restart kubelet"
    echo ""
    print_info "验证配置："
    echo "  sudo crictl info | grep -A20 registry"
}

# 验证安装
verify_installation() {
    print_header "步骤 6: 验证安装"

    print_info "检查容器状态..."
    docker ps --filter "name=registry" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
    echo ""

    print_info "测试 registry API..."
    if curl -s http://localhost:5000/v2/_catalog > /dev/null; then
        print_success "业务仓库 API 正常"
    else
        print_error "业务仓库 API 异常"
    fi

    if curl -s http://localhost:5001/v2/_catalog > /dev/null; then
        print_success "缓存仓库 API 正常"
    else
        print_error "缓存仓库 API 异常"
    fi
}

# 打印使用说明
print_usage() {
    print_header "安装完成！"

    # 获取本机 IP
    LOCAL_IP=$(hostname -I | awk '{print $1}')

    echo ""
    print_success "所有服务已启动完成！"
    echo ""
    echo "========================================="
    echo "访问地址："
    echo "========================================="
    echo "业务镜像仓库 API:  http://localhost:5000"
    echo "缓存镜像仓库 API:  http://localhost:5001"
    echo ""
    echo "业务仓库 Web UI:   http://${LOCAL_IP}:8082"
    echo "缓存仓库 Web UI:   http://${LOCAL_IP}:8083"
    echo ""
    echo "========================================="
    echo "使用示例："
    echo "========================================="
    echo ""
    echo "1. 构建并推送业务镜像："
    echo "   docker build -t localhost:5000/ljwx/myapp:dev ."
    echo "   docker push localhost:5000/ljwx/myapp:dev"
    echo ""
    echo "2. 在 Kubernetes Deployment 中使用："
    echo "   image: localhost:5000/ljwx/myapp:dev"
    echo "   imagePullPolicy: IfNotPresent"
    echo ""
    echo "3. 验证缓存功能："
    echo "   sudo crictl pull docker.io/library/nginx:1.27"
    echo "   (第二次拉取会明显更快)"
    echo ""
    echo "========================================="
    echo "下一步："
    echo "========================================="
    if [ "$CONTAINERD_INSTALLED" = true ]; then
        echo "1. 配置 containerd (参考上面的配置内容)"
        echo "2. 重启 containerd 和 kubelet"
        echo "3. 验证配置是否生效"
    else
        echo "containerd 未安装，如果使用 k8s，请安装并配置 containerd"
    fi
    echo ""
    echo "详细文档请参考: DEV-REGISTRY-SETUP.md"
    echo ""
}

# ========================================
# 主函数
# ========================================
main() {
    print_header "本地 Docker Registry 系统安装"
    echo "安装内容："
    echo "  - 业务私有镜像仓库 (localhost:5000)"
    echo "  - Docker Hub 代理缓存 (localhost:5001)"
    echo "  - Web UI (8082, 8083)"
    echo ""

    # 执行安装步骤
    check_root
    check_docker
    check_containerd
    create_directories
    create_config_files
    start_registries
    start_web_ui
    configure_containerd
    verify_installation
    print_usage
}

# 运行主函数
main
