# ServerMan 安装与更新

适用于使用 systemd 的 Debian / Ubuntu VPS（AMD64、ARM64）。需要有 ServerMan 私有仓库读取权限的 GitHub 账号。此仓库只提供引导脚本。

## 安装或接管已有的 deb 安装

在受信任的 VPS 的交互式 SSH 终端执行。系统需要有 curl，使用 root 登录时可将命令末尾的 `sudo bash` 改为 `bash`。

```bash
curl -fsSL https://raw.githubusercontent.com/JsonPager/serverman-install/main/install.sh | sudo bash
```

脚本以 root 权限运行，可先查看 [install.sh](install.sh)。需要时会从系统软件源安装 GitHub CLI。首次使用请在自己的浏览器打开 https://github.com/login/device ，输入终端显示的设备码并核对授权范围。不要将设备码发给别人。无需向脚本提交 GitHub 密码。

脚本复用 root 的 GitHub CLI 登录状态。没有系统密钥环时，GitHub CLI 可能将凭据以明文存入 root 的配置目录。可执行 `sudo gh auth logout --hostname github.com` 清除本机登录，下次更新需要重新授权。若要撤销授权，请在 GitHub 账户设置中操作。

## 更新

```bash
sudo serverman update
```

每次执行时读取最新正式版，校验 GitHub Release 的 SHA-256、包名、架构和版本后通过 APT 安装。已安装同版或更高版本时跳过。更新可能重启面板。再次运行首次安装命令可以更新引导脚本本身。
