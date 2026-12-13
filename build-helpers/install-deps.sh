#!/bin/bash
# 安装 Emacs 31.1 编译所需依赖库。
# sudo 密码通过 zenity 图形对话框输入，不会落盘。
set -u

export DISPLAY="${DISPLAY:-:1}"
export XAUTHORITY="${XAUTHORITY:-$HOME/.Xauthority}"

PKGS="texinfo libgnutls28-dev libxpm-dev libgif-dev libgccjit-13-dev
      libxml2-dev libtree-sitter-dev libmagickwand-dev libotf-dev
      libm17n-dev libacl1-dev libjansson-dev libgpm-dev libwebpdemux2"

# ---------- 1. 密码对话框 ----------
pw=$(zenity --password \
        --title="需要管理员权限 (sudo)" \
        --text="Emacs 31.1 编译需要安装以下开发库：\n\n$(echo $PKGS | tr ' ' '\n' | sed 's/^/  • /')\n\n请输入当前用户 lcp 的 sudo 密码：" \
        2>/dev/null)
rc=$?
if [ $rc -ne 0 ]; then
    echo "STATUS=CANCELLED (用户取消对话框, rc=$rc)"
    exit 20
fi
if [ -z "$pw" ]; then
    echo "STATUS=EMPTY_PASSWORD (未输入密码)"
    exit 21
fi

# ---------- 2. 验证并缓存 sudo 凭据 ----------
if ! printf '%s\n' "$pw" | sudo -S -p '' -v 2>/dev/null; then
    unset pw
    zenity --error --title="密码错误" --text="sudo 认证失败，请重新运行脚本。" 2>/dev/null
    echo "STATUS=AUTH_FAILED"
    exit 22
fi
unset pw
echo "STATUS=SUDO_OK"

# ---------- 3. 安装 ----------
sudo -n apt-get update -qq
echo "STATUS=APT_UPDATE_RC=$?"

sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends $PKGS
echo "STATUS=APT_INSTALL_RC=$?"

# ---------- 4. 复核 ----------
echo "---- 依赖复核 ----"
missing=0
for p in $PKGS; do
    s=$(dpkg-query -W -f='${Status}' "$p" 2>/dev/null)
    if [ "$s" = "install ok installed" ]; then
        printf 'OK   %-22s %s\n' "$p" "$(dpkg-query -W -f='${Version}' $p 2>/dev/null)"
    else
        printf 'MISS %-22s\n' "$p"; missing=1
    fi
done
echo "STATUS=MISSING=$missing"
