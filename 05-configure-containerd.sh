#!/bin/bash
# 配置 containerd 使用本地 registry

echo "配置 containerd registry mirrors..."

# 备份原配置文件
if [ -f /etc/containerd/config.toml ]; then
    echo "备份原配置文件..."
    sudo cp /etc/containerd/config.toml /etc/containerd/config.toml.backup.$(date +%Y%m%d_%H%M%S)
else
    echo "生成默认配置文件..."
    sudo mkdir -p /etc/containerd
    sudo containerd config default | sudo tee /etc/containerd/config.toml >/dev/null
fi

echo ""
echo "========================================="
echo "重要：手动配置步骤"
echo "========================================="
echo "请手动编辑 /etc/containerd/config.toml，添加以下配置："
echo ""
cat containerd-registry-config.toml
echo ""
echo "========================================="
echo "配置位置提示："
echo "1. 找到 [plugins.\"io.containerd.grpc.v1.cri\".registry] 段落"
echo "2. 添加上述 mirrors 和 configs 配置"
echo "3. 保存文件后重启 containerd 和 kubelet"
echo ""
echo "或者，您可以运行以下命令自动添加配置："
echo "  sudo bash -c 'cat containerd-registry-config.toml >> /etc/containerd/config.toml'"
echo ""
echo "========================================="
echo "重启服务："
echo "========================================="
echo "  sudo systemctl restart containerd"
echo "  sudo systemctl restart kubelet"
echo ""
echo "验证配置："
echo "  sudo crictl info | grep -A20 registry"
echo ""
