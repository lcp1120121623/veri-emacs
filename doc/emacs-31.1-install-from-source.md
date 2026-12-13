# GNU Emacs 31.1 源码编译安装记录

> 目标：把 Emacs 31.1 从源码编译并安装到独立前缀 `AppEmacs`，不触碰系统 `/usr/bin/emacs`（29.x），
> 编译期依赖通过 apt 补齐，sudo 密码以**图形对话框**方式输入。
>
> 记录时间：2026-12-13 20:05 CST　主机：`lcp-MS`（`/home/lcp`）

---

## 1. 环境概览

| 项目 | 值 |
|---|---|
| 发行版 | Ubuntu 24.04.5 LTS (noble)，内核 7.0.0-44-generic x86_64 |
| 编译器 | gcc 13.3.0 (`gcc (Ubuntu 13.3.0-6ubuntu2~24.04.2) 13.3.0`) |
| 桌面/显示 | X11，`DISPLAY=:1`，`XDG_SESSION_TYPE=x11` |
| 硬件 | 32 逻辑核，78 GB 内存，`/home` 剩余 390 GB |
| 源码包 | `~/LCP_LAB_0/veri-emacs/emacs-31.1.tar.xz`（57 977 476 B，已解压） |
| 源码树 | `~/LCP_LAB_0/veri-emacs/emacs-31.1/` |
| 安装前缀 | `~/LCP_LAB_0/veri-emacs/AppEmacs/`（用户可写，**安装过程不需要 sudo**） |

本次流程产出/使用的辅助文件：

| 路径 | 说明 |
|---|---|
| `build-helpers/install-deps.sh` | 带 zenity 密码框的依赖安装脚本 |
| `build-helpers/build.log` | 第二次（成功那次）`make` 的完整日志，1 022 行 |
| `doc/emacs-31.1-install-from-source.md` | 本文件 |

---

## 2. 目录布局

```
~/LCP_LAB_0/veri-emacs/
├── emacs-31.1.tar.xz              # 官方源码包
├── emacs-31.1/                    # 源码树（就地编译，in-tree build）
│   ├── src/emacs  src/emacs.pdmp  # 构建产物
│   ├── native-lisp/**/*.eln       # 328 个 AOT 原生编译产物
│   └── lisp/*.elc                 # 289 个字节码文件
├── AppEmacs/                      # 安装前缀（190 MB）
│   ├── bin/emacs -> emacs-31.1    # 可执行 + emacsclient/etags/ebrowse
│   ├── libexec/emacs/31.1/x86_64-pc-linux-gnu/*.pdmp
│   ├── lib/emacs/31.1/native-lisp/**/*.eln
│   └── share/emacs/31.1/{lisp,etc,site-lisp}、share/info/
├── build-helpers/
└── doc/
```

---

## 3. 步骤一：补齐编译依赖（sudo + 图形密码框）

### 3.1 为什么需要 sudo

`/usr/include`、`/usr/lib` 下的开发库必须由 root 通过 apt 安装；而源码编译与 `make install`
全部发生在自己的 `$HOME` 下，**不需要 root**。

### 3.2 检查缺口

```bash
# 已就绪（无需处理）：build-essential、libgtk-3-dev、libncurses-dev、libharfbuzz-dev、
# librsvg2-dev、libsqlite3-dev、libdbus-1-dev、libtiff-dev、libwebp-dev、
# libjpeg-turbo8-dev、libpng-dev、libx11-dev、libselinux1-dev、libfontconfig-dev
#
# 缺失：
texinfo libgnutls28-dev libxpm-dev libgif-dev libgccjit-13-dev libxml2-dev \
libtree-sitter-dev libmagickwand-dev libotf-dev libm17n-dev libacl1-dev \
libjansson-dev libgpm-dev libwebpdemux2
```

> 注意：源码树里原本存在一份 `config.log`（19:51），是之前一次失败的 configure 留下的，
> 失败原因是缺 **libXpm、libgif、gnutls** 三个必需库：
>
> ```
> configure:29509: error: The following required libraries were not found:
>     libXpm libgif/libungif gnutls
> ```
>
> 所以这三个包不只是"锦上添花"，缺了 configure 直接报错退出。

### 3.3 密码对话框脚本

`build-helpers/install-deps.sh`（完整内容）：

```bash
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
if [ $rc -ne 0 ]; then echo "STATUS=CANCELLED (用户取消对话框, rc=$rc)"; exit 20; fi
if [ -z "$pw" ]; then echo "STATUS=EMPTY_PASSWORD (未输入密码)"; exit 21; fi

# ---------- 2. 验证并缓存 sudo 凭据 ----------
if ! printf '%s\n' "$pw" | sudo -S -p '' -v 2>/dev/null; then
    unset pw
    zenity --error --title="密码错误" --text="sudo 认证失败，请重新运行脚本。" 2>/dev/null
    echo "STATUS=AUTH_FAILED"; exit 22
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
```

执行：

```bash
chmod +x build-helpers/install-deps.sh
./build-helpers/install-deps.sh
```

### 3.4 实现要点

* **密码来源**：`zenity --password`，标准输出即密码；取消则退出码非 0，脚本立即中止（`exit 20`）。
* **只验证一次**：`sudo -S -v` 先认证并写入 sudo 时间戳缓存（15 分钟），后续用 `sudo -n` 复用，
  避免每条命令都弹框。密码只经管道传递，不写文件、不进 history。
* **非交互安装**：`DEBIAN_FRONTEND=noninteractive` + `-y`，避免 apt 在无终端时卡在 debconf。
* `--no-install-recommends` 只装真正需要的开发包，减少无关依赖。

### 3.5 安装结果（14 个包，全部 OK）

| 包 | 版本 | 作用 |
|---|---|---|
| `texinfo` | 7.1-3build2 | `makeinfo`，生成 info 手册 |
| `libgnutls28-dev` | 3.8.3-1.1ubuntu3.6 | TLS/HTTPS（url-retrieve、ERC、package.el 必需） |
| `libxpm-dev` | 1:3.5.17-1ubuntu0.24.04.2 | XPM 图像（configure 必需项） |
| `libgif-dev` | 5.2.2-1ubuntu1.2 | GIF 图像（configure 必需项） |
| `libgccjit-13-dev` | 13.3.0-6ubuntu2~24.04.2 | **native-comp**：把 Lisp 编译成 `.eln` |
| `libtree-sitter-dev` | 0.20.8-2 | tree-sitter 语法树（treesit） |
| `libxml2-dev` | 2.9.14+dfsg-1.3ubuntu3.10 | libxml2，`libxml-parse-html-region` / eww |
| `libjansson-dev` | 2.14-2build2 | JSON（`json-parse-string`） |
| `libmagickwand-dev` | 8:6.9.12.98+dfsg1-5.2build2 | ImageMagick（31 版默认关闭，见 §4.3） |
| `libotf-dev` | 0.9.16-4build2 | OpenType 复杂文本整形 |
| `libm17n-dev` | 1.8.4-1build2 | m17n，组合字符/复杂文字 |
| `libacl1-dev` | 2.3.2-1build1.1 | 文件 ACL 支持 |
| `libgpm-dev` | 1.20.7-11 | 控制台鼠标 |
| `libwebpdemux2` | 1.3.2-0.4build3 | WebP 动画解码 |

> **沙箱/容器提示**：若在设了 `no_new_privs` 的受限环境里执行，`sudo` 会直接失败：
> `sudo: The "no new privileges" flag is set, which prevents sudo from running as root.`
> 这不是密码问题，密码框再输入也没用——必须让该命令在沙箱外（`danger-full-access`）运行。
> 本次即为此原因把安装命令放到沙箱外执行，密码仍由对话框输入。

---

## 4. 步骤二：配置（configure）

```bash
cd ~/LCP_LAB_0/veri-emacs/emacs-31.1
./configure --prefix=/home/lcp/LCP_LAB_0/veri-emacs/AppEmacs \
            --with-native-compilation=aot \
            --with-tree-sitter \
            --with-x-toolkit=gtk3 \
            --with-xwidgets          # 2026-12-13 追加：内置 WebKit 浏览器
```

（本次实际命令行还带了 `--with-json`，见 §4.3 警告。）

### 4.1 选项说明

| 选项 | 含义 |
|---|---|
| `--prefix=.../AppEmacs` | 独立安装前缀，与系统 Emacs 互不影响，卸载只需 `rm -rf AppEmacs` |
| `--with-native-compilation=aot` | 构建期**提前**（ahead-of-time）把 328 个预加载 Lisp 文件编译成 `.eln`；启动即可用原生代码，首次使用无需现场编译 |
| `--with-tree-sitter` | 启用 `treesit`，为 31 版内置的树形解析（如 `c-ts-mode`）提供支持 |
| `--with-x-toolkit=gtk3` | GTK3 图形界面（沿用系统的 gtk3 + cairo） |

### 4.2 configure 结果摘要（末尾片段，逐行照录）

```
  Does Emacs use -lwebp?                                  yes
  Does Emacs use -lsqlite3?                               yes
  Does Emacs use cairo?                                   yes
  Does Emacs use -llcms2?                                 yes
  Does Emacs use imagemagick?                             no
  Does Emacs use native APIs for images?                  no
  Does Emacs support sound?                               yes
  Does Emacs use -lgpm?                                   yes
  Does Emacs use -ldbus?                                  yes
  Does Emacs use -lgconf?                                 no
  Does Emacs use GSettings?                               yes
  Does Emacs use a file notification library?             yes (inotify)
  Does Emacs use access control lists?                    yes -lacl -lattr
  Does Emacs use -lselinux?                               no
  Does Emacs use -lgnutls?                                yes
  Does Emacs use -lxml2?                                  yes
  Does Emacs use -lfreetype?                              yes
  Does Emacs use HarfBuzz?                                yes
  Does Emacs use -lm17n-flt?                              yes
  Does Emacs use -lotf?                                   yes
  Does Emacs use -lxft?                                   no
  Does Emacs use -lsystemd?                               no
  Does Emacs use -ltree-sitter?                           yes
  Does Emacs use the GMP library?                         yes
  Does Emacs directly use zlib?                           yes
  Does Emacs have dynamic modules support?                yes
  Does Emacs use toolkit scroll bars?                     yes
  Does Emacs support Xwidgets?                            yes   # 追加前为 no
  Does Emacs have threading support in lisp?              yes
  Does Emacs support the portable dumper?                 yes
  Which dumping strategy does Emacs use?                  pdumper
  Does Emacs have native lisp compiler?                   yes
  Does Emacs use version 2 of the X Input Extension?      yes
  Does Emacs generate a smaller-size Japanese dictionary? no
```

配置成功后生成 `Makefile`、`src/config.h`、`src/epaths.h` 等；可通过
`./config.status --config` 复核当时使用的完整参数。

### 4.3 两条需要知道的提示

1. **`configure: WARNING: unrecognized options: --with-json`**
   Emacs 31 已移除该开关——只要系统里有 `libjansson` 就自动启用 JSON 支持，这条警告无影响。

2. **`Does Emacs use imagemagick? no`** —— 即使已装 `libmagickwand-dev`。
   在 `configure.ac` 中 ImageMagick 是 `OPTION_DEFAULT_OFF`（`MagickWand >= 7` 或 `Wand >= 6.3.5`），
   31 版主推内建图像 API，默认不启用。如需启用（一般不必，且会拖慢大图渲染）：

   ```bash
   ./configure ... --with-imagemagick
   ```

   同理 `-lselinux / -lxft / systemd / Xwidgets` 均为按需/默认关闭项，非缺失。

---

## 5. 步骤三：编译

### 5.1 第一次尝试（失败）

```bash
cd ~/LCP_LAB_0/veri-emacs/emacs-31.1
make -j24
```

在 AOT 原生编译阶段中断：

```
Error: permission-denied ("Creating directory" "权限不够" "/home/lcp/.cache/emacs" "shadowfile.el")
make[4]: *** [Makefile:447：shadowfile.eln] 错误 255
make[3]: *** [Makefile:459：compile-eln-aot] 错误 2
make[2]: *** [Makefile:935：../native-lisp] 错误 2
make[1]: *** [Makefile:546：src] 错误 2
make[1]: *** [Makefile:410：advice-on-failure] 错误 2     # ← Emacs 构建系统的"出错时打印日志尾巴"
```

**原因**：native-comp 需要一个缓存目录（默认 `~/.cache/emacs`），而当时的执行环境把
可写范围限制在工作区内，`~/.cache` 不可写。**与源码、依赖无关。**

### 5.2 处理办法与重新编译

把缓存目录指到工作区内再 build（`make` 会从断点继续，无需 `make clean`）：

```bash
mkdir -p ~/LCP_LAB_0/veri-emacs/.cache
cd ~/LCP_LAB_0/veri-emacs/emacs-31.1
XDG_CACHE_HOME=~/LCP_LAB_0/veri-emacs/.cache make -j24
```

一次通过。本次耗时：依赖约 3 分钟、configure 约 2 分钟、编译约 4 分钟、install 约 1 分钟
（32 核并行；正常桌面环境直接用 `make -j$(nproc)`，不需要 `XDG_CACHE_HOME`）。

> 说明：`XDG_CACHE_HOME` 只影响本次构建的临时产物位置；安装好的 Emacs 运行时仍按自身规则
> 使用 `~/.cache/emacs`（或 `~/.emacs.d/eln-cache`），与本次构建无关。

---

## 6. 步骤四：安装

```bash
cd ~/LCP_LAB_0/veri-emacs/emacs-31.1
XDG_CACHE_HOME=~/LCP_LAB_0/veri-emacs/.cache make install
```

安装动作（`make install` 的实质）：

```
install -c src/emacs            $PREFIX/bin/emacs-31.1
install -c src/emacs.pdmp       $PREFIX/libexec/emacs/31.1/x86_64-pc-linux-gnu/emacs-<fingerprint>.pdmp
ln -s emacs-31.1                $PREFIX/bin/emacs
install ... native-lisp/**/*.eln $PREFIX/lib/emacs/31.1/native-lisp/...
```

安装后体积 190 MB。

---

## 7. 步骤五：验证

### 7.1 版本与核心能力

```bash
export PATH=~/LCP_LAB_0/veri-emacs/AppEmacs/bin:$PATH
emacs --version
# GNU Emacs 31.1
# Copyright (C) 2026 Free Software Foundation, Inc.
```

批处理自检结果：

| 能力 | 结果 |
|---|---|
| `emacs-version` | `31.1` |
| `native-comp-available-p` | `t` |
| `treesit-available-p` | `t` |
| `json-parse-string` | `t` |
| `sqlite-available-p` | `t` |
| `gnutls-available-p` | `t`（列出完整 cipher/extension 列表） |
| `module-load`（动态模块） | `t` |
| `libxml-parse-xml-region` | `(a nil hi)`，正常 |
| 图像：svg / png / jpeg / webp / tiff / gif / xpm | 全部 `t` |
| 构建产物 | 328 个 `.eln`（源码树与安装目录一致），289 个 `.elc` |

### 7.2 GUI 冒烟测试

```bash
DISPLAY=:1 emacs -Q --eval '(progn (message "GUI-OK window-system=%s" window-system)
                                   (run-at-time 5 nil (lambda () (kill-emacs 0))))'
# 退出码 0，窗口正常显示
```

出现的 `dconf-CRITICAL ... /run/user/1000/dconf/user: 权限不够` 提示，是受限执行环境下
无法写用户 dconf 所致，普通登录会话中不会出现，也不影响 Emacs 功能。

---

## 8. 日常使用

系统原本还有 `/usr/bin/emacs`（Ubuntu 29.3，经 `update-alternatives` 指向 `emacs-gtk`），
`emacs` 默认仍解析到它。三种切换方式任选：

```bash
# A. 仅当前 shell
export PATH=~/LCP_LAB_0/veri-emacs/AppEmacs/bin:$PATH

# B. 长期生效（写入 shell 配置，注意放在系统 PATH 之前）
echo 'export PATH=$HOME/LCP_LAB_0/veri-emacs/AppEmacs/bin:$PATH' >> ~/.bashrc

# C. 桌面启动项
cat > ~/.local/share/applications/emacs-31.1.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Emacs 31.1
GenericName=Text Editor
Exec=/home/lcp/LCP_LAB_0/veri-emacs/AppEmacs/bin/emacs %F
Icon=emacs
Terminal=false
Categories=Development;TextEditor;
MimeType=text/plain;
EOF
```

`emacsclient` 同样在 `AppEmacs/bin/` 下；若想用守护进程模式：

```bash
~/LCP_LAB_0/veri-emacs/AppEmacs/bin/emacs --daemon
~/LCP_LAB_0/veri-emacs/AppEmacs/bin/emacsclient -c -a ""
```

---

## 9. 重新构建 / 升级 / 卸载

```bash
# 增量重编（改了源码或补丁后）
cd ~/LCP_LAB_0/veri-emacs/emacs-31.1 && make -j24 && make install

# 换了 configure 参数后彻底重来
make distclean && ./configure <同上参数> && make -j24 && make install

# 卸载：删掉前缀即可，系统文件零改动
rm -rf ~/LCP_LAB_0/veri-emacs/AppEmacs
```

---

## 10. 排错速查

| 现象 | 原因 / 处理 |
|---|---|
| `configure: error: The following required libraries were not found: libXpm libgif ... gnutls` | 缺 `libxpm-dev libgif-dev libgnutls28-dev`；装好重跑 configure |
| `configure: WARNING: unrecognized options: --with-json` | Emacs 31 已内建 jansson 支持，忽略 |
| `-lgccjit: No such file or directory`（config.log 中） | 缺 `libgccjit-13-dev`，native-comp 会被静默关闭；装上后 summary 应显示 `native lisp compiler? yes` |
| `Error: permission-denied ("Creating directory" ... "/home/*/.cache/emacs")` | 执行环境限制写 `~/.cache`；设置 `XDG_CACHE_HOME` 到可写目录后重跑 `make` |
| `sudo: The "no new privileges" flag is set` | 容器/沙箱禁用提权，与密码无关；需在沙箱外执行 apt |
| `Does Emacs use imagemagick? no` | 31 版默认关闭，不是错误；需要时加 `--with-imagemagick` |
| `dconf-CRITICAL ... dconf will not work properly` | 无法写 `/run/user/1000/dconf`；不影响使用，正常会话不出现 |
| 编译后按 `<prefix>/bin/emacs` 仍是旧版本 | `PATH` 中 `/usr/bin` 优先；按 §8 调整顺序 |

---

## 11. 本次结论

* Emacs **31.1** 已成功构建并安装于 `/home/lcp/LCP_LAB_0/veri-emacs/AppEmacs`，不使用 sudo 完成安装；
* 编译期 14 个缺失开发库经 **zenity 密码对话框** 授权 apt 安装，全部就绪；
* 关键特性全部生效：GTK3 图形界面、AOT native-comp、tree-sitter、gnutls、HarfBuzz、m17n/OTF、
  JSON、SQLite3、libxml2、动态模块、pdumper、7 种图像格式；
* 唯一需要记住的坑：在受限环境里编译原生代码要让 `XDG_CACHE_HOME` 可写。
