# 本地 Docker Registry 开发环境搭建指南

## 目录

- [背景与目标](#背景与目标)
- [架构设计](#架构设计)
- [快速开始](#快速开始)
- [详细部署步骤](#详细部署步骤)
- [使用指南](#使用指南)
- [常见问题](#常见问题)
- [生产环境迁移](#生产环境迁移)

---

## 背景与目标

### 为什么选择 Registry + Cache 而不是 Harbor？

在开发环境中，我们需要一个**轻量级、稳定、易于维护**的镜像仓库解决方案。相比于 Harbor，本方案具有以下优势：

| 特性 | 本方案 (Registry) | Harbor |
|------|------------------|---------|
| **资源占用** | 低（4个容器） | 高（10+个容器） |
| **部署复杂度** | 简单（一键脚本） | 复杂（需要数据库、Redis等） |
| **启动时间** | 快（< 30秒） | 慢（2-5分钟） |
| **稳定性** | 高（组件少） | 中（组件多，故障点多） |
| **适用场景** | 开发环境 | 生产环境 |

### 核心目标

1. **业务镜像管理**：提供私有镜像仓库存储业务镜像
2. **公共镜像加速**：自动缓存 Docker Hub 镜像，加速拉取
3. **可视化管理**：通过 Web UI 管理镜像
4. **k8s 集成**：无缝集成到 Kubernetes 集群

---

## 架构设计

### 系统架构图

```
┌─────────────────────────────────────────────────────────────┐
│                    Linux 开发服务器                           │
│                                                               │
│  ┌────────────────────┐       ┌─────────────────────────┐   │
│  │  registry-private  │       │   registry-cache        │   │
│  │  (业务镜像仓库)      │       │   (Docker Hub 缓存)      │   │
│  │  Port: 5000        │       │   Port: 5001            │   │
│  │  /opt/registry/    │       │   /opt/registry/        │   │
│  │  private/data      │       │   cache/data            │   │
│  └─────────┬──────────┘       └───────────┬─────────────┘   │
│            │                              │                  │
│  ┌─────────▼──────────┐       ┌───────────▼─────────────┐   │
│  │   registry-ui      │       │  registry-cache-ui      │   │
│  │   Port: 8082       │       │   Port: 8083            │   │
│  └────────────────────┘       └─────────────────────────┘   │
│                                                               │
│  ┌───────────────────────────────────────────────────────┐   │
│  │              containerd (CRI)                         │   │
│  │   - Mirror: localhost:5000 (业务镜像)                  │   │
│  │   - Mirror: localhost:5001 (Docker Hub 缓存)          │   │
│  └─────────────────────┬─────────────────────────────────┘   │
│                        │                                      │
│  ┌─────────────────────▼─────────────────────────────────┐   │
│  │            Kubernetes Cluster                         │   │
│  │   - 业务 Pod 使用 localhost:5000/ljwx/myapp:dev        │   │
│  │   - 公共镜像通过 localhost:5001 自动缓存               │   │
│  └───────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────┘
```

### 组件说明

| 组件 | 端口 | 功能 | 数据目录 |
|------|------|------|----------|
| **registry-private** | 5000 | 业务私有镜像仓库 | `/opt/registry/private/data` |
| **registry-cache** | 5001 | Docker Hub 代理缓存 | `/opt/registry/cache/data` |
| **registry-ui** | 8082 | 业务仓库 Web UI | - |
| **registry-cache-ui** | 8083 | 缓存仓库 Web UI | - |

### 数据流

1. **业务镜像流程**：
   ```
   开发者 → docker build → docker push localhost:5000/ljwx/myapp:dev
         → registry-private → k8s pull → Pod 运行
   ```

2. **公共镜像流程**：
   ```
   k8s pull docker.io/nginx → containerd → localhost:5001
         → registry-cache (缓存未命中) → Docker Hub → 下载并缓存
         → 下次拉取直接从缓存读取（速度快）
   ```

---

## 快速开始

### 前置要求

- **操作系统**：Linux (Ubuntu 20.04+ / CentOS 8+ / Debian 11+)
- **Docker**：20.10+
- **Kubernetes**：1.24+ (可选)
- **containerd**：1.6+ (如果使用 k8s)
- **权限**：sudo 权限
- **磁盘空间**：至少 50GB 可用空间

### 一键安装

```bash
# 1. 克隆或下载脚本到服务器
cd /tmp
wget https://your-repo/install-local-registry.sh
chmod +x install-local-registry.sh

# 2. 运行安装脚本
./install-local-registry.sh

# 3. 根据提示手动配置 containerd（如果使用 k8s）
sudo vim /etc/containerd/config.toml
# 添加 registry mirrors 配置（见脚本输出）

# 4. 重启服务
sudo systemctl restart containerd
sudo systemctl restart kubelet
```

安装完成后，访问 Web UI：
- 业务仓库：`http://<服务器IP>:8082`
- 缓存仓库：`http://<服务器IP>:8083`

---

## 详细部署步骤

如果您想了解每个步骤的细节或需要手动部署，请按以下步骤操作。

### 步骤 1：创建目录结构

```bash
sudo mkdir -p /opt/registry/private/data
sudo mkdir -p /opt/registry/cache/data
sudo mkdir -p /opt/registry/cache/config
sudo chmod -R 755 /opt/registry
```

### 步骤 2：配置业务仓库

创建配置文件 `/opt/registry/private/config.yml`：

```yaml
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
```

启动业务仓库容器：

```bash
docker run -d \
  --name registry-private \
  --restart=always \
  -p 5000:5000 \
  -v /opt/registry/private/data:/var/lib/registry \
  -v /opt/registry/private/config.yml:/etc/docker/registry/config.yml \
  registry:2
```

验证：

```bash
curl http://localhost:5000/v2/_catalog
# 应返回: {"repositories":[]}
```

### 步骤 3：配置缓存仓库

创建配置文件 `/opt/registry/cache/config/config.yml`：

```yaml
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
```

启动缓存仓库容器：

```bash
docker run -d \
  --name registry-cache \
  --restart=always \
  -p 5001:5001 \
  -v /opt/registry/cache/data:/var/lib/registry \
  -v /opt/registry/cache/config:/etc/docker/registry \
  registry:2
```

验证：

```bash
curl http://localhost:5001/v2/_catalog
# 应返回: {"repositories":[]}
```

### 步骤 4：启动 Web UI

**业务仓库 UI**：

```bash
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
```

**缓存仓库 UI**：

```bash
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
```

### 步骤 5：配置 containerd

编辑 `/etc/containerd/config.toml`，添加以下配置：

```toml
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
```

重启服务：

```bash
sudo systemctl restart containerd
sudo systemctl restart kubelet
```

验证配置：

```bash
sudo crictl info | grep -A20 registry
```

---

## 使用指南

### 业务镜像管理

#### 1. 构建镜像

假设您有一个项目 `stock-recommender`，在项目根目录下：

```bash
# 构建镜像（注意镜像名格式）
docker build -t localhost:5000/ljwx/stock-recommender:dev .
```

#### 2. 推送镜像

```bash
docker push localhost:5000/ljwx/stock-recommender:dev
```

#### 3. 在 Kubernetes 中使用

创建 Deployment：

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: stock-recommender
spec:
  replicas: 2
  selector:
    matchLabels:
      app: stock-recommender
  template:
    metadata:
      labels:
        app: stock-recommender
    spec:
      containers:
      - name: stock-recommender
        image: localhost:5000/ljwx/stock-recommender:dev
        imagePullPolicy: IfNotPresent  # 重要：避免每次都拉取
        ports:
        - containerPort: 8080
```

部署：

```bash
kubectl apply -f deployment-stock-recommender.yaml
```

#### 4. 通过 Web UI 管理

访问 `http://<服务器IP>:8082`，您可以：
- 查看所有镜像和标签
- 删除不需要的镜像
- 查看镜像的详细信息（层、大小、创建时间等）

### 公共镜像缓存验证

#### 方法 1：使用 crictl（推荐）

```bash
# 第一次拉取（会缓存）
sudo crictl pull docker.io/library/nginx:1.27

# 删除镜像
sudo crictl rmi docker.io/library/nginx:1.27

# 第二次拉取（应明显更快）
time sudo crictl pull docker.io/library/nginx:1.27
```

#### 方法 2：通过 Kubernetes Pod

创建测试 Pod：

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: nginx-test
spec:
  containers:
  - name: nginx
    image: nginx:1.27  # 会自动走缓存
```

#### 方法 3：查看缓存 UI

访问 `http://<服务器IP>:8083`，您应该能看到缓存的公共镜像。

### 镜像命名规范

为了便于将来迁移到生产环境，请遵循以下命名规范：

```
<registry>/<namespace>/<project>:<tag>

示例：
localhost:5000/ljwx/stock-recommender:dev          # 开发环境
localhost:5000/ljwx/stock-recommender:staging      # 预发布环境
localhost:5000/ljwx/stock-recommender:v1.0.0       # 版本标签
```

建议的 tag 策略：
- `dev` - 开发环境
- `staging` - 预发布环境
- `latest` - 最新稳定版（不推荐用于生产）
- `v{major}.{minor}.{patch}` - 语义化版本号（推荐）
- `{git-commit-sha}` - Git commit SHA（用于追溯）

---

## 常见问题

### Q1: 端口冲突怎么办？

如果端口 5000、5001、8082、8083 已被占用，可以修改端口映射：

```bash
# 例如：将 5000 改为 15000
docker run -d \
  --name registry-private \
  --restart=always \
  -p 15000:5000 \  # 修改这里
  # ... 其他参数保持不变
```

同时需要修改：
1. containerd 配置中的 endpoint
2. Web UI 的 REGISTRY_URL
3. 业务镜像的 registry 地址

### Q2: containerd 配置不生效怎么办？

1. **检查配置文件语法**：

```bash
# 验证配置文件语法
sudo containerd config dump | grep -A30 registry
```

2. **确认服务已重启**：

```bash
sudo systemctl status containerd
sudo systemctl status kubelet
```

3. **查看日志排查问题**：

```bash
sudo journalctl -u containerd -f
sudo journalctl -u kubelet -f
```

4. **常见错误**：
   - 配置段落重复（多次添加相同配置）
   - TOML 语法错误（缩进、引号）
   - endpoint URL 格式错误（应为 `http://` 而非 `https://`）

### Q3: 如何清理缓存数据？

**清理所有缓存**：

```bash
# 停止容器
docker stop registry-cache

# 删除缓存数据
sudo rm -rf /opt/registry/cache/data/*

# 重启容器
docker start registry-cache
```

**清理特定镜像**：

```bash
# 通过 Web UI 删除（推荐）
# 访问 http://<服务器IP>:8083，点击镜像，点击删除按钮

# 或通过 API 删除
curl -X DELETE http://localhost:5001/v2/<repository>/manifests/<digest>
```

### Q4: 为什么拉取公共镜像还是很慢？

可能的原因：

1. **首次拉取**：首次拉取需要从 Docker Hub 下载，会比较慢
2. **缓存未命中**：不同的标签会被视为不同的镜像
3. **网络问题**：检查服务器到 Docker Hub 的网络连接

验证缓存是否工作：

```bash
# 检查缓存目录大小（应该在增长）
sudo du -sh /opt/registry/cache/data

# 检查缓存仓库日志
docker logs registry-cache | tail -50
```

### Q5: 如何备份镜像数据？

**业务镜像备份**：

```bash
# 备份整个数据目录
sudo tar -czf registry-private-backup-$(date +%Y%m%d).tar.gz \
  /opt/registry/private/data

# 或者只备份配置
sudo cp /opt/registry/private/config.yml \
  /backup/registry-private-config-$(date +%Y%m%d).yml
```

**恢复数据**：

```bash
# 停止容器
docker stop registry-private

# 解压备份
sudo tar -xzf registry-private-backup-20240101.tar.gz -C /

# 重启容器
docker start registry-private
```

### Q6: Docker 无法推送镜像到本地仓库

错误信息：`http: server gave HTTP response to HTTPS client`

**解决方案**：配置 Docker daemon 允许 insecure registry

编辑 `/etc/docker/daemon.json`：

```json
{
  "insecure-registries": ["localhost:5000", "localhost:5001"]
}
```

重启 Docker：

```bash
sudo systemctl restart docker
```

### Q7: 如何监控 registry 健康状态？

**API 健康检查**：

```bash
# 业务仓库
curl http://localhost:5000/v2/

# 缓存仓库
curl http://localhost:5001/v2/
```

**容器状态检查**：

```bash
# 查看所有 registry 相关容器
docker ps --filter "name=registry"

# 查看容器日志
docker logs registry-private --tail 100
docker logs registry-cache --tail 100
```

**磁盘空间监控**：

```bash
# 查看数据目录大小
du -sh /opt/registry/*/data

# 设置告警（当超过 40GB 时）
USAGE=$(du -s /opt/registry/private/data | awk '{print $1}')
if [ $USAGE -gt 41943040 ]; then
  echo "警告：registry 数据目录已超过 40GB"
fi
```

### Q8: 如何限制 registry 的存储大小？

Registry 本身不提供配额限制，可以通过以下方式：

1. **使用 Docker volume 限制**（需要 LVM 支持）
2. **定期清理旧镜像**（推荐）
3. **监控 + 告警 + 手动清理**

清理脚本示例：

```bash
#!/bin/bash
# 清理 30 天前的镜像

# 运行 registry 垃圾回收
docker exec registry-private bin/registry garbage-collect \
  /etc/docker/registry/config.yml

# 重启容器以释放磁盘空间
docker restart registry-private
```

---

## 生产环境迁移

当开发环境验证完成后，可以迁移到 Contabo 或其他云服务器的生产环境。

### 迁移准备

1. **镜像命名规范**：确保所有镜像遵循统一的命名规范
2. **标签管理**：使用语义化版本号（v1.0.0）而非 dev/staging
3. **数据导出**：导出所有业务镜像

### 迁移步骤

#### 方案 1：使用 Harbor（推荐生产环境）

1. **在生产服务器上安装 Harbor**：

```bash
# 下载 Harbor 离线安装包
wget https://github.com/goharbor/harbor/releases/download/v2.10.0/harbor-offline-installer-v2.10.0.tgz

# 解压并配置
tar xzvf harbor-offline-installer-v2.10.0.tgz
cd harbor
cp harbor.yml.tmpl harbor.yml

# 修改配置
vim harbor.yml
# 设置 hostname, https 证书, admin 密码等

# 安装
sudo ./install.sh
```

2. **迁移镜像到 Harbor**：

```bash
# 在开发服务器上
docker pull localhost:5000/ljwx/stock-recommender:v1.0.0
docker tag localhost:5000/ljwx/stock-recommender:v1.0.0 \
  harbor.example.com/ljwx/stock-recommender:v1.0.0
docker push harbor.example.com/ljwx/stock-recommender:v1.0.0
```

3. **更新 k8s Deployment**：

```yaml
spec:
  containers:
  - name: stock-recommender
    image: harbor.example.com/ljwx/stock-recommender:v1.0.0
    # 添加 imagePullSecrets（如果配置了认证）
  imagePullSecrets:
  - name: harbor-secret
```

#### 方案 2：继续使用 Registry（简单场景）

如果生产环境规模较小，可以继续使用 Registry：

1. **在生产服务器上运行相同的安装脚本**
2. **配置 HTTPS**（生产环境必须使用 HTTPS）
3. **配置认证**（添加基本认证或 OAuth）
4. **迁移镜像**（同方案 1）

#### HTTPS 配置示例

生成自签名证书（或使用 Let's Encrypt）：

```bash
# 生成证书
sudo mkdir -p /opt/registry/certs
sudo openssl req -newkey rsa:4096 -nodes -sha256 \
  -keyout /opt/registry/certs/domain.key \
  -x509 -days 365 \
  -out /opt/registry/certs/domain.crt
```

修改 registry 启动命令：

```bash
docker run -d \
  --name registry-private \
  --restart=always \
  -p 443:5000 \
  -v /opt/registry/private/data:/var/lib/registry \
  -v /opt/registry/certs:/certs \
  -e REGISTRY_HTTP_TLS_CERTIFICATE=/certs/domain.crt \
  -e REGISTRY_HTTP_TLS_KEY=/certs/domain.key \
  registry:2
```

### 基本认证配置

```bash
# 安装 htpasswd
sudo apt-get install apache2-utils

# 创建密码文件
sudo mkdir -p /opt/registry/auth
sudo htpasswd -Bc /opt/registry/auth/htpasswd admin

# 启动 registry 时添加认证
docker run -d \
  --name registry-private \
  --restart=always \
  -p 5000:5000 \
  -v /opt/registry/private/data:/var/lib/registry \
  -v /opt/registry/auth:/auth \
  -e REGISTRY_AUTH=htpasswd \
  -e REGISTRY_AUTH_HTPASSWD_REALM="Registry Realm" \
  -e REGISTRY_AUTH_HTPASSWD_PATH=/auth/htpasswd \
  registry:2

# 使用时需要先登录
docker login localhost:5000 -u admin
```

### 迁移检查清单

- [ ] 所有镜像已导出并验证
- [ ] 生产环境 registry 已配置 HTTPS
- [ ] 已配置认证和授权
- [ ] k8s 集群已配置 imagePullSecrets
- [ ] 已更新所有 Deployment 的镜像地址
- [ ] 已配置备份策略
- [ ] 已配置监控和告警
- [ ] 已测试镜像拉取和部署

---

## 附录

### 相关脚本文件

- `install-local-registry.sh` - 一键安装脚本
- `01-create-directories.sh` - 创建目录结构
- `02-start-registry-private.sh` - 启动业务仓库
- `03-start-registry-cache.sh` - 启动缓存仓库
- `04-start-registry-ui.sh` - 启动 Web UI
- `05-configure-containerd.sh` - 配置 containerd
- `06-verify-cache.sh` - 验证缓存功能
- `examples/build-push-example.sh` - 镜像构建推送示例
- `examples/deployment-stock-recommender.yaml` - k8s Deployment 示例
- `examples/Dockerfile.example` - Dockerfile 示例

### 参考资料

- [Docker Registry 官方文档](https://docs.docker.com/registry/)
- [containerd 官方文档](https://containerd.io/docs/)
- [joxit/docker-registry-ui](https://github.com/Joxit/docker-registry-ui)
- [Harbor 官方文档](https://goharbor.io/docs/)

### 联系与支持

如有问题，请联系 DevOps 团队或提交 Issue。

---

**文档版本**: v1.0.0
**最后更新**: 2024-01-01
**维护者**: DevOps Team
