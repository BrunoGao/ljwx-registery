# macOS 本地 Docker Registry 使用指南

## 重要说明

这是 **macOS 专用版本**，针对 macOS 系统的特殊情况进行了优化：

### macOS 特殊配置

1. **端口变更**
   - ❌ 原计划：5000 (业务仓库), 5001 (缓存)
   - ✅ 实际使用：**15000 (业务仓库), 15001 (缓存)**
   - 原因：macOS 端口 5000 被 AirPlay Receiver 占用，5001 可能被其他服务占用

2. **数据目录**
   - ❌ Linux: `/opt/registry/`
   - ✅ macOS: `~/registry/`
   - 原因：避免使用 sudo，数据存储在用户目录

3. **缓存功能限制**
   - ⚠️ macOS Docker Desktop 不支持 registry mirror 配置
   - ⚠️ 缓存仓库在 macOS 上**仅供测试**，不会自动缓存 docker pull
   - ✅ 缓存功能主要用于 **Linux 服务器 + containerd 环境**

---

## 快速开始

### 安装

```bash
# 使用 macOS 专用安装脚本
./install-local-registry-macos.sh
```

安装完成后，您将看到 4 个正在运行的容器：
- `registry-private` - 业务镜像仓库
- `registry-cache` - Docker Hub 缓存仓库
- `registry-ui` - 业务仓库 Web UI
- `registry-cache-ui` - 缓存仓库 Web UI

---

## 访问地址

| 服务 | 地址 | 说明 |
|------|------|------|
| 业务仓库 API | http://localhost:15000 | 推送/拉取业务镜像 |
| 缓存仓库 API | http://localhost:15001 | Docker Hub 缓存（测试用） |
| 业务仓库 UI | http://localhost:8082 | 可视化管理业务镜像 |
| 缓存仓库 UI | http://localhost:8083 | 查看缓存镜像 |

---

## 使用示例

### 1. 推送业务镜像

```bash
# 构建镜像
docker build -t localhost:15000/ljwx/myapp:v1.0.0 .

# 推送到私有仓库
docker push localhost:15000/ljwx/myapp:v1.0.0

# 验证推送成功
curl http://localhost:15000/v2/_catalog
```

### 2. 拉取业务镜像

```bash
# 删除本地镜像
docker rmi localhost:15000/ljwx/myapp:v1.0.0

# 从私有仓库拉取
docker pull localhost:15000/ljwx/myapp:v1.0.0
```

### 3. 查看镜像列表

```bash
# 通过 API 查询
curl http://localhost:15000/v2/_catalog | jq .

# 查询特定镜像的 tags
curl http://localhost:15000/v2/ljwx/myapp/tags/list | jq .

# 或者访问 Web UI: http://localhost:8082
```

### 4. 删除镜像

**方法 1：通过 Web UI（推荐）**
1. 访问 http://localhost:8082
2. 找到要删除的镜像
3. 点击删除按钮

**方法 2：通过 API**
```bash
# 获取镜像 digest
DIGEST=$(curl -s -H "Accept: application/vnd.docker.distribution.manifest.v2+json" \
  http://localhost:15000/v2/ljwx/myapp/manifests/v1.0.0 | jq -r .config.digest)

# 删除镜像
curl -X DELETE http://localhost:15000/v2/ljwx/myapp/manifests/$DIGEST

# 运行垃圾回收
docker exec registry-private bin/registry garbage-collect /etc/docker/registry/config.yml
docker restart registry-private
```

---

## 常见操作

### 查看容器状态

```bash
docker ps --filter "name=registry"
```

### 查看容器日志

```bash
# 业务仓库日志
docker logs registry-private --tail 50

# 缓存仓库日志
docker logs registry-cache --tail 50

# UI 日志
docker logs registry-ui --tail 50
```

### 重启服务

```bash
# 重启所有 registry 容器
docker restart registry-private registry-cache registry-ui registry-cache-ui

# 或者重新运行安装脚本
./install-local-registry-macos.sh
```

### 停止服务

```bash
# 停止所有 registry 容器
docker stop registry-private registry-cache registry-ui registry-cache-ui
```

### 完全卸载

```bash
# 停止并删除所有容器
docker stop registry-private registry-cache registry-ui registry-cache-ui
docker rm registry-private registry-cache registry-ui registry-cache-ui

# 删除数据目录（可选）
rm -rf ~/registry
```

---

## 数据管理

### 数据目录

```
~/registry/
├── private/
│   └── data/          # 业务镜像数据
└── cache/
    ├── data/          # 缓存镜像数据
    └── config/        # 缓存仓库配置
```

### 备份数据

```bash
# 备份业务镜像
tar -czf ~/registry-backup-$(date +%Y%m%d).tar.gz ~/registry/private/data

# 恢复数据
docker stop registry-private
tar -xzf ~/registry-backup-20240101.tar.gz -C ~/
docker start registry-private
```

### 清理缓存

```bash
# 清理缓存仓库数据
docker stop registry-cache
rm -rf ~/registry/cache/data/*
docker start registry-cache
```

---

## 集成到开发工作流

### Docker Compose 示例

```yaml
version: '3.8'
services:
  myapp:
    image: localhost:15000/ljwx/myapp:dev
    ports:
      - "3000:3000"
    environment:
      - NODE_ENV=development
```

### CI/CD 集成

如果您使用 GitHub Actions 或其他 CI/CD：

```yaml
# .github/workflows/build.yml
name: Build and Push

on:
  push:
    branches: [ main ]

jobs:
  build:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v3

      - name: Build image
        run: docker build -t localhost:15000/ljwx/myapp:${{ github.sha }} .

      - name: Push to registry
        run: docker push localhost:15000/ljwx/myapp:${{ github.sha }}
```

---

## 故障排除

### 问题 1：端口被占用

**错误**：`Bind for 0.0.0.0:15000 failed: port is already allocated`

**解决方案**：
```bash
# 查看哪个进程占用端口
lsof -i :15000

# 停止旧容器
docker stop $(docker ps -q --filter "publish=15000")

# 重新运行安装脚本
./install-local-registry-macos.sh
```

### 问题 2：推送失败

**错误**：`denied: requested access to the resource is denied`

**解决方案**：
```bash
# 检查 Docker daemon 配置
cat ~/.docker/daemon.json

# 如果不存在，创建配置文件
echo '{"insecure-registries": ["localhost:15000", "localhost:15001"]}' > ~/.docker/daemon.json

# 重启 Docker Desktop
```

### 问题 3：Web UI 无法访问

**检查步骤**：
```bash
# 1. 检查容器是否运行
docker ps --filter "name=registry-ui"

# 2. 检查容器日志
docker logs registry-ui --tail 20

# 3. 测试端口
curl http://localhost:8082

# 4. 重启 UI 容器
docker restart registry-ui registry-cache-ui
```

### 问题 4：macOS 端口 5000 被占用

**原因**：macOS AirPlay Receiver 默认占用端口 5000

**解决方案**：
- ✅ 使用 macOS 专用脚本（已自动使用端口 15000）
- ❌ 不要使用 Linux 版本的脚本（`install-local-registry.sh`）

**永久禁用 AirPlay Receiver（可选）**：
1. 打开"系统设置" → "通用" → "隔空播放接收器"
2. 取消勾选"允许隔空播放接收器"

---

## 性能优化

### 1. 增加 Docker Desktop 资源

1. 打开 Docker Desktop
2. Settings → Resources
3. 建议配置：
   - CPUs: 4+
   - Memory: 8GB+
   - Disk: 100GB+

### 2. 定期清理

```bash
# 清理未使用的镜像
docker image prune -a

# 清理未使用的容器
docker container prune

# 清理 registry 数据（慎用）
docker exec registry-private bin/registry garbage-collect \
  /etc/docker/registry/config.yml
docker restart registry-private
```

---

## 迁移到 Linux 服务器

当您需要将本地开发的镜像部署到 Linux 服务器时：

### 方法 1：导出/导入镜像

```bash
# 在 macOS 上导出
docker save localhost:15000/ljwx/myapp:v1.0.0 -o myapp.tar

# 复制到 Linux 服务器
scp myapp.tar user@server:/tmp/

# 在 Linux 服务器上导入
docker load -i /tmp/myapp.tar
docker tag localhost:15000/ljwx/myapp:v1.0.0 localhost:5000/ljwx/myapp:v1.0.0
docker push localhost:5000/ljwx/myapp:v1.0.0
```

### 方法 2：直接推送到远程 registry

```bash
# 在 macOS 上重新标记
docker tag localhost:15000/ljwx/myapp:v1.0.0 registry.company.com/ljwx/myapp:v1.0.0

# 推送到远程 registry
docker push registry.company.com/ljwx/myapp:v1.0.0
```

---

## Linux 服务器部署

如果需要在 Linux 服务器上部署完整的 registry 系统：

```bash
# 使用 Linux 版本的安装脚本
./install-local-registry.sh

# Linux 版本使用的端口：
# - 业务仓库: localhost:5000
# - 缓存仓库: localhost:5001
# - 支持 containerd registry mirrors
# - 支持 Kubernetes 集成
```

详细文档请参考：[DEV-REGISTRY-SETUP.md](DEV-REGISTRY-SETUP.md)

---

## 最佳实践

### 1. 镜像命名规范

```bash
# 推荐格式
localhost:15000/<namespace>/<project>:<tag>

# 示例
localhost:15000/ljwx/stock-recommender:v1.0.0     # 版本号
localhost:15000/ljwx/stock-recommender:20240126   # 日期
localhost:15000/ljwx/stock-recommender:abc123def  # Git SHA

# 避免
localhost:15000/ljwx/stock-recommender:latest     # 不明确
localhost:15000/ljwx/stock-recommender            # 缺少 tag
```

### 2. 定期备份

```bash
# 添加到 crontab 每日备份
crontab -e

# 添加以下行（每天凌晨 2 点备份）
0 2 * * * tar -czf ~/backups/registry-$(date +\%Y\%m\%d).tar.gz ~/registry/private/data
```

### 3. 监控磁盘使用

```bash
# 查看数据目录大小
du -sh ~/registry/private/data
du -sh ~/registry/cache/data

# 设置告警（当超过 10GB 时）
USAGE=$(du -s ~/registry/private/data | awk '{print $1}')
if [ $USAGE -gt 10485760 ]; then
  echo "警告：registry 数据目录已超过 10GB"
fi
```

---

## 技术支持

### 查看完整文档

- [README.md](README.md) - 项目概览
- [DEV-REGISTRY-SETUP.md](DEV-REGISTRY-SETUP.md) - 完整技术文档（Linux 环境）
- [VERIFICATION-CHECKLIST.md](VERIFICATION-CHECKLIST.md) - 验证清单

### 相关资源

- [Docker Registry 官方文档](https://docs.docker.com/registry/)
- [Docker Desktop for Mac](https://docs.docker.com/desktop/mac/)

---

## 版本历史

| 版本 | 日期 | 说明 |
|------|------|------|
| v1.0.0 | 2024-11-26 | macOS 初始版本，端口 15000/15001 |

---

**注意**：本文档仅适用于 macOS 环境。如需在 Linux 服务器部署，请参考 [DEV-REGISTRY-SETUP.md](DEV-REGISTRY-SETUP.md)
