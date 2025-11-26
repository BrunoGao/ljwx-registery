# 本地 Docker Registry 系统

轻量级的本地镜像仓库解决方案，替代 Harbor 用于开发环境。

## ⚠️ 重要提示

- **macOS 用户**：请使用 `./install-local-registry-macos.sh` 并阅读 [README-MACOS.md](README-MACOS.md)
  - macOS 使用端口 **15000/15001**（5000/5001 被系统占用）
  - 数据存储在 `~/registry/`（不需要 sudo）

- **Linux 用户**：请使用 `./install-local-registry.sh` 并阅读本文档
  - Linux 使用端口 **5000/5001**
  - 数据存储在 `/opt/registry/`
  - 支持 containerd + Kubernetes 集成

## 特性

- **业务私有仓库** (localhost:5000) - 存储和管理业务镜像
- **Docker Hub 缓存** (localhost:5001) - 自动缓存公共镜像，加速拉取
- **Web UI 管理** - 可视化管理镜像（端口 8082, 8083）
- **Kubernetes 集成** - 无缝集成到 k8s 集群
- **轻量快速** - 仅 4 个容器，< 30 秒启动

## 快速开始

### 前置要求

- Linux 服务器（Ubuntu/CentOS/Debian）
- Docker 20.10+
- 可选：Kubernetes 1.24+ + containerd 1.6+

### 一键安装

```bash
# 下载并运行安装脚本
chmod +x install-local-registry.sh
./install-local-registry.sh
```

### 访问 Web UI

- 业务仓库：`http://<服务器IP>:8082`
- 缓存仓库：`http://<服务器IP>:8083`

## 使用示例

### 推送业务镜像

```bash
# 构建镜像
docker build -t localhost:5000/ljwx/myapp:dev .

# 推送到私有仓库
docker push localhost:5000/ljwx/myapp:dev
```

### 在 Kubernetes 中使用

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: myapp
spec:
  template:
    spec:
      containers:
      - name: myapp
        image: localhost:5000/ljwx/myapp:dev
        imagePullPolicy: IfNotPresent
```

### 验证缓存功能

```bash
# 第一次拉取（会缓存）
sudo crictl pull docker.io/library/nginx:1.27

# 第二次拉取（明显更快）
sudo crictl pull docker.io/library/nginx:1.27
```

## 文档

- **[完整部署指南](DEV-REGISTRY-SETUP.md)** - 详细的部署步骤和使用说明
- **[验证清单](VERIFICATION-CHECKLIST.md)** - 实施后验证步骤

## 项目结构

```
.
├── README.md                              # 本文件
├── DEV-REGISTRY-SETUP.md                  # 完整文档
├── VERIFICATION-CHECKLIST.md              # 验证清单
├── install-local-registry.sh              # 一键安装脚本
├── 01-create-directories.sh               # 创建目录
├── 02-start-registry-private.sh           # 启动业务仓库
├── 03-start-registry-cache.sh             # 启动缓存仓库
├── 04-start-registry-ui.sh                # 启动 Web UI
├── 05-configure-containerd.sh             # 配置 containerd
├── 06-verify-cache.sh                     # 验证缓存
├── config-private-registry.yml            # 业务仓库配置
├── config-cache-registry.yml              # 缓存仓库配置
├── containerd-registry-config.toml        # containerd 配置片段
└── examples/
    ├── build-push-example.sh              # 构建推送示例
    ├── deployment-stock-recommender.yaml  # k8s Deployment 示例
    └── Dockerfile.example                 # Dockerfile 示例
```

## 架构

```
┌─────────────────────────────────────────────────────────┐
│                  Linux 开发服务器                        │
│                                                          │
│  ┌──────────────┐              ┌──────────────┐         │
│  │ registry-    │              │ registry-    │         │
│  │ private      │              │ cache        │         │
│  │ :5000        │              │ :5001        │         │
│  └──────┬───────┘              └──────┬───────┘         │
│         │                             │                 │
│  ┌──────▼───────┐              ┌──────▼───────┐         │
│  │ Web UI       │              │ Web UI       │         │
│  │ :8082        │              │ :8083        │         │
│  └──────────────┘              └──────────────┘         │
│                                                          │
│  ┌──────────────────────────────────────────┐           │
│  │          containerd + Kubernetes         │           │
│  └──────────────────────────────────────────┘           │
└─────────────────────────────────────────────────────────┘
```

## 常见问题

### 端口被占用怎么办？

修改脚本中的端口映射（例如 `-p 15000:5000`）

### containerd 配置不生效？

```bash
# 检查配置
sudo crictl info | grep -A20 registry

# 重启服务
sudo systemctl restart containerd kubelet
```

### 如何清理缓存？

```bash
docker stop registry-cache
sudo rm -rf /opt/registry/cache/data/*
docker start registry-cache
```

更多问题请查看 [完整文档](DEV-REGISTRY-SETUP.md#常见问题)

## 生产环境迁移

开发验证完成后，可以迁移到生产环境：

1. **推荐使用 Harbor**（生产级功能）
2. **或继续使用 Registry**（需配置 HTTPS + 认证）

详细迁移指南请查看 [生产环境迁移章节](DEV-REGISTRY-SETUP.md#生产环境迁移)

## 支持

如有问题，请查看文档或联系 DevOps 团队。

## License

MIT
