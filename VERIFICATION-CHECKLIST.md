# 实施完成后验证清单

使用本清单验证整套方案是否正确部署和运行。

## 基础环境检查

### 1. Docker 环境

```bash
# 检查 Docker 版本
docker --version
# 预期：Docker version 20.10+ 或更高

# 检查 Docker 服务状态
sudo systemctl status docker
# 预期：active (running)
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 2. 目录结构

```bash
# 检查目录是否创建
ls -la /opt/registry/

# 预期输出：
# drwxr-xr-x ... private
# drwxr-xr-x ... cache
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

## Registry 容器检查

### 3. 容器运行状态

```bash
# 检查所有 registry 容器
docker ps --filter "name=registry" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

# 预期输出 4 个容器：
# registry-private       Up ... 0.0.0.0:5000->5000/tcp
# registry-cache         Up ... 0.0.0.0:5001->5001/tcp
# registry-ui            Up ... 0.0.0.0:8082->80/tcp
# registry-cache-ui      Up ... 0.0.0.0:8083->80/tcp
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 4. 容器日志检查

```bash
# 检查业务仓库日志（无错误）
docker logs registry-private --tail 20

# 检查缓存仓库日志（无错误）
docker logs registry-cache --tail 20
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

## API 功能检查

### 5. 业务仓库 API

```bash
# 测试业务仓库 API
curl -i http://localhost:5000/v2/

# 预期：HTTP/1.1 200 OK
# 预期响应头：Docker-Distribution-Api-Version: registry/2.0
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 6. 缓存仓库 API

```bash
# 测试缓存仓库 API
curl -i http://localhost:5001/v2/

# 预期：HTTP/1.1 200 OK
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 7. 查询镜像列表

```bash
# 业务仓库（初始应为空）
curl http://localhost:5000/v2/_catalog

# 预期：{"repositories":[]}

# 缓存仓库（初始应为空）
curl http://localhost:5001/v2/_catalog

# 预期：{"repositories":[]}
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

## Web UI 检查

### 8. 业务仓库 UI

```bash
# 获取服务器 IP
ip addr show | grep 'inet ' | grep -v '127.0.0.1'

# 在浏览器中访问：http://<服务器IP>:8082
# 预期：看到 "LJWX Private Registry" 页面
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 9. 缓存仓库 UI

```bash
# 在浏览器中访问：http://<服务器IP>:8083
# 预期：看到 "DockerHub Cache Registry" 页面
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

## Containerd 配置检查（如果使用 k8s）

### 10. Containerd 配置验证

```bash
# 检查 containerd 是否安装
which containerd
# 预期：/usr/bin/containerd 或类似路径

# 检查配置文件
sudo cat /etc/containerd/config.toml | grep -A10 "registry.mirrors"

# 预期：看到 localhost:5000 和 localhost:5001 的配置
```

**状态**: ⬜ 通过 / ⬜ 未通过 / ⬜ 不适用（未使用 k8s）

---

### 11. Containerd 服务状态

```bash
# 检查 containerd 服务
sudo systemctl status containerd
# 预期：active (running)

# 检查 kubelet 服务（如果使用 k8s）
sudo systemctl status kubelet
# 预期：active (running)
```

**状态**: ⬜ 通过 / ⬜ 未通过 / ⬜ 不适用

---

### 12. Crictl 配置验证

```bash
# 使用 crictl 查看 registry 配置
sudo crictl info | grep -A20 registry

# 预期：看到 mirrors 配置，包含：
# - localhost:5000
# - localhost:5001
```

**状态**: ⬜ 通过 / ⬜ 未通过 / ⬜ 不适用

---

## 业务镜像推送拉取测试

### 13. Docker 推送测试

```bash
# 创建测试镜像
docker pull alpine:latest
docker tag alpine:latest localhost:5000/test/alpine:latest

# 推送到私有仓库
docker push localhost:5000/test/alpine:latest

# 预期：推送成功，无错误
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 14. 验证镜像已推送

```bash
# 通过 API 查询
curl http://localhost:5000/v2/_catalog

# 预期：{"repositories":["test/alpine"]}

# 查询 tags
curl http://localhost:5000/v2/test/alpine/tags/list

# 预期：{"name":"test/alpine","tags":["latest"]}
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 15. Web UI 验证

```bash
# 在浏览器中访问：http://<服务器IP>:8082
# 预期：看到 test/alpine 镜像
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 16. Docker 拉取测试

```bash
# 删除本地镜像
docker rmi localhost:5000/test/alpine:latest

# 从私有仓库拉取
docker pull localhost:5000/test/alpine:latest

# 预期：拉取成功
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

## 公共镜像缓存测试（如果使用 containerd）

### 17. 首次拉取（建立缓存）

```bash
# 清理可能存在的镜像
sudo crictl rmi docker.io/library/nginx:1.27 2>/dev/null || true

# 首次拉取（记录时间）
echo "开始时间: $(date '+%H:%M:%S')"
time sudo crictl pull docker.io/library/nginx:1.27
echo "结束时间: $(date '+%H:%M:%S')"

# 记录耗时（秒）：_______
```

**状态**: ⬜ 通过 / ⬜ 未通过 / ⬜ 不适用

---

### 18. 二次拉取（使用缓存）

```bash
# 删除镜像
sudo crictl rmi docker.io/library/nginx:1.27

# 二次拉取（应该更快）
echo "开始时间: $(date '+%H:%M:%S')"
time sudo crictl pull docker.io/library/nginx:1.27
echo "结束时间: $(date '+%H:%M:%S')"

# 记录耗时（秒）：_______
# 预期：明显快于首次拉取（至少 50% 以上提速）
```

**状态**: ⬜ 通过 / ⬜ 未通过 / ⬜ 不适用

---

### 19. 缓存仓库验证

```bash
# 通过 API 查询缓存仓库
curl http://localhost:5001/v2/_catalog

# 预期：{"repositories":["library/nginx"]}

# 在浏览器中访问：http://<服务器IP>:8083
# 预期：看到 library/nginx 镜像
```

**状态**: ⬜ 通过 / ⬜ 未通过 / ⬜ 不适用

---

### 20. 缓存数据目录检查

```bash
# 检查缓存目录大小
sudo du -sh /opt/registry/cache/data

# 预期：大小 > 0（说明有数据被缓存）
# 实际大小：_______
```

**状态**: ⬜ 通过 / ⬜ 未通过 / ⬜ 不适用

---

## Kubernetes 集成测试（如果使用 k8s）

### 21. 创建测试 Pod

```bash
# 创建测试 Pod YAML
cat > /tmp/test-pod.yaml <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: registry-test-pod
spec:
  containers:
  - name: test
    image: localhost:5000/test/alpine:latest
    command: ["sleep", "3600"]
  restartPolicy: Never
EOF

# 部署 Pod
kubectl apply -f /tmp/test-pod.yaml
```

**状态**: ⬜ 通过 / ⬜ 未通过 / ⬜ 不适用

---

### 22. 验证 Pod 运行

```bash
# 等待 Pod 启动
kubectl wait --for=condition=Ready pod/registry-test-pod --timeout=60s

# 检查 Pod 状态
kubectl get pod registry-test-pod

# 预期：STATUS = Running
```

**状态**: ⬜ 通过 / ⬜ 未通过 / ⬜ 不适用

---

### 23. 清理测试资源

```bash
# 删除测试 Pod
kubectl delete pod registry-test-pod

# 删除测试镜像（可选）
docker rmi localhost:5000/test/alpine:latest
curl -X DELETE http://localhost:5000/v2/test/alpine/manifests/$(curl -s http://localhost:5000/v2/test/alpine/manifests/latest -H "Accept: application/vnd.docker.distribution.manifest.v2+json" | jq -r .config.digest)
```

**状态**: ⬜ 完成

---

## 高级功能测试

### 24. 镜像删除测试（业务仓库）

```bash
# 推送一个临时镜像
docker pull alpine:3.18
docker tag alpine:3.18 localhost:5000/test/alpine-delete:v1
docker push localhost:5000/test/alpine-delete:v1

# 在 Web UI (http://<服务器IP>:8082) 中删除该镜像
# 预期：可以成功删除
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 25. 健康检查测试

```bash
# 检查容器健康状态
docker inspect registry-private | grep -A5 "Health"
docker inspect registry-cache | grep -A5 "Health"

# 或通过 API 检查
curl http://localhost:5000/v2/
curl http://localhost:5001/v2/

# 预期：都返回 200 OK
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

## 性能和稳定性测试

### 26. 并发推送测试

```bash
# 并发推送 5 个镜像
for i in {1..5}; do
  (docker pull alpine:3.$((14+i)) && \
   docker tag alpine:3.$((14+i)) localhost:5000/test/alpine:3.$((14+i)) && \
   docker push localhost:5000/test/alpine:3.$((14+i))) &
done
wait

# 检查所有镜像是否成功推送
curl http://localhost:5000/v2/test/alpine/tags/list

# 预期：看到所有 tags
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 27. 重启容器测试

```bash
# 重启所有 registry 容器
docker restart registry-private registry-cache registry-ui registry-cache-ui

# 等待 10 秒
sleep 10

# 验证所有容器正常运行
docker ps --filter "name=registry" | grep -c "Up"

# 预期：输出 4（4 个容器都在运行）
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 28. 服务器重启测试

```bash
# 记录当前容器数量和镜像数量
docker ps --filter "name=registry" | wc -l
curl http://localhost:5000/v2/_catalog

# 重启服务器
sudo reboot

# 服务器启动后，验证：
# 1. 所有容器自动启动（--restart=always）
docker ps --filter "name=registry"

# 2. 数据持久化正常（镜像还在）
curl http://localhost:5000/v2/_catalog
```

**状态**: ⬜ 通过 / ⬜ 未通过 / ⬜ 跳过

---

## 最终检查

### 29. 磁盘空间检查

```bash
# 检查数据目录大小
df -h /opt/registry

# 确保有足够的空间（建议至少 20GB 可用）
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

### 30. 文档验证

```bash
# 确认所有文档文件存在
ls -la | grep -E "README.md|DEV-REGISTRY-SETUP.md|VERIFICATION-CHECKLIST.md"

# 预期：3 个文件都存在
```

**状态**: ⬜ 通过 / ⬜ 未通过

---

## 验证总结

### 统计

- **基础检查** (1-2): __/2 通过
- **容器检查** (3-4): __/2 通过
- **API 检查** (5-7): __/3 通过
- **Web UI 检查** (8-9): __/2 通过
- **Containerd 检查** (10-12): __/3 通过（或 N/A）
- **镜像测试** (13-16): __/4 通过
- **缓存测试** (17-20): __/4 通过（或 N/A）
- **K8s 测试** (21-23): __/3 通过（或 N/A）
- **高级测试** (24-25): __/2 通过
- **性能测试** (26-28): __/3 通过
- **最终检查** (29-30): __/2 通过

### 总体状态

⬜ **完全通过** - 所有测试通过，系统运行正常
⬜ **部分通过** - 大部分测试通过，有少量问题需要修复
⬜ **未通过** - 重要测试失败，需要排查问题

### 问题记录

如有未通过的测试，请记录问题：

1. **测试编号**: ___
   **问题描述**: _______________
   **解决方案**: _______________

2. **测试编号**: ___
   **问题描述**: _______________
   **解决方案**: _______________

3. **测试编号**: ___
   **问题描述**: _______________
   **解决方案**: _______________

---

## 下一步

验证通过后：

1. ⬜ 配置定期备份（参考 DEV-REGISTRY-SETUP.md）
2. ⬜ 设置监控和告警
3. ⬜ 培训团队成员使用方法
4. ⬜ 规划生产环境迁移（如需要）

---

**验证日期**: ___________
**验证人员**: ___________
**服务器信息**: ___________
**签名**: ___________
