#!/bin/bash
# ServerMan bootstrap v1
set -euo pipefail

serverman_main() {
    if (( EUID != 0 )); then echo '请使用 sudo 运行。' >&2; return 1; fi
    if (( $# > 1 )) || [[ ${1:-update} != update ]]; then
        echo '用法：sudo serverman update' >&2
        return 1
    fi
    export PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root GH_NO_UPDATE_NOTIFIER=1
    unset GH_HOST GH_REPO GH_CONFIG_DIR XDG_CONFIG_HOME
    local repo=JsonPager/ServerMan cmd=/usr/local/bin/serverman
    local info tag asset digest version name status installed tmp
    if [[ ! -d /run/systemd/system ]] || ! command -v apt-get >/dev/null; then
        echo '需要使用 systemd 的 Debian 或 Ubuntu。' >&2
        return 1
    fi
    case $(dpkg --print-architecture) in
        amd64|arm64) ;;
        *) echo '仅支持 AMD64 和 ARM64。' >&2; return 1 ;;
    esac
    exec 8>/run/serverman-bootstrap.lock
    flock -n 8 || { echo '安装或更新正在运行。' >&2; return 1; }
    if [[ -L $cmd || -e $cmd ]]; then
        if [[ -L $cmd || ! -f $cmd ]] || ! grep -qxF '# ServerMan bootstrap v1' "$cmd"; then
            echo "已有其他程序使用 $cmd，停止安装。" >&2
            return 1
        fi
    fi
    local refreshed=0
    if ! command -v gh >/dev/null; then
        apt-get update
        refreshed=1
        apt-get install -y --no-remove gh ca-certificates
    fi
    if ! gh api user --hostname github.com --jq .login >/dev/null 2>&1; then
        echo '请在自己的浏览器打开 https://github.com/login/device 并输入下方设备码。'
        echo 'GitHub CLI 会保存 root 的授权。无系统密钥环时，凭据可能以明文保存在 root 的配置文件中。'
        gh auth login --hostname github.com --web --git-protocol https </dev/tty
        gh api user --hostname github.com --jq .login >/dev/null || {
            echo '未能确认 GitHub 登录，请检查网络和 root 的 GitHub CLI 授权。' >&2
            return 1
        }
    fi
    info=$(gh api "repos/$repo/releases/latest" --hostname github.com --jq '
        .tag_name as $tag | .assets[] |
        select(.name == ("serverman_" + ($tag | ltrimstr("v")) + "_all.deb")) |
        [$tag, .id, .digest] | @tsv') || {
        echo '无法读取最新正式版，请检查网络和当前 GitHub 账号的仓库权限。' >&2
        return 1
    }
    read -r tag asset digest <<< "$info"
    if [[ ! $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ || ! $asset =~ ^[0-9]+$ ||
          ! $digest =~ ^sha256:[0-9a-f]{64}$ || $info == *$'\n'* ]]; then
        echo '安装包或 SHA-256 信息不完整，已停止。' >&2
        return 1
    fi
    version=${tag#v}
    name=serverman_${version}_all.deb
    status=$(dpkg-query -W -f='${Status}' serverman 2>/dev/null || true)
    installed=$(dpkg-query -W -f='${Version}' serverman 2>/dev/null || true)
    echo "当前版本 ${installed:-未安装}，最新正式版 $version"
    if [[ $status == *' ok installed' ]] && dpkg --compare-versions "$installed" ge "$version"; then
        echo '无需更新。'
    else
        if [[ -n $installed ]] && dpkg --compare-versions "$installed" gt "$version"; then
            echo '本机版本更高，已停止以避免降级。' >&2
            return 1
        fi
        tmp=$(mktemp -d /tmp/serverman.XXXXXXXX)
        trap "rm -f -- '$tmp/$name'; rmdir -- '$tmp'" EXIT
        gh api -H 'Accept: application/octet-stream' --hostname github.com "repos/$repo/releases/assets/$asset" > "$tmp/$name"
        cd "$tmp"
        printf '%s  %s\n' "${digest#sha256:}" "$name" | sha256sum -c -
        if [[ $(dpkg-deb -f "$name" Package) != serverman ||
              $(dpkg-deb -f "$name" Version) != "$version" ||
              $(dpkg-deb -f "$name" Architecture) != all ]]; then
            echo '安装包元数据不匹配，已停止。' >&2
            return 1
        fi
        (( refreshed )) || apt-get update
        apt-get install -y --no-remove "$tmp/$name"
        echo "ServerMan $tag 安装完成。"
    fi
    if [[ $0 != "$cmd" ]]; then
        mkdir -p /usr/local/bin
        local stage
        stage=$(mktemp /usr/local/bin/.serverman.XXXXXXXX)
        {
            printf '%s\n' '#!/bin/bash' '# ServerMan bootstrap v1' 'set -euo pipefail'
            declare -f serverman_main
            echo 'serverman_main "$@"'
        } > "$stage"
        chmod 755 "$stage"
        mv -fT "$stage" "$cmd"
    fi
    echo '下次更新请执行 sudo serverman update'
}

serverman_main "$@"
