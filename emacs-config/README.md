# FPGA / Verilog / SystemVerilog / Vivado Emacs 配置

Emacs 31.1（`../AppEmacs`）的独立配置目录，**不影响** `~/.emacs.d`（Spacemacs）与
`~/.config/emacs`。通过 `--init-directory` 加载，插件装在 `elpa/` 内，随目录整体可迁移。

## 启动

```bash
# 推荐：用启动器（会自动把 tools/verible/bin 加进 PATH）
~/LCP_LAB_0/veri-emacs/AppEmacs/bin/fpga-emacs blink.sv

# 终端模式
~/LCP_LAB_0/veri-emacs/AppEmacs/bin/fpga-emacs -nw blink.sv

# 守护进程 + 客户端（启动快）
~/LCP_LAB_0/veri-emacs/AppEmacs/bin/fpga-emacs --daemon
~/LCP_LAB_0/veri-emacs/AppEmacs/bin/emacsclient -c -a ""

# 等价的手工方式
emacs --init-directory=~/LCP_LAB_0/veri-emacs/emacs-config blink.sv
```

启动后左侧会自动显示 treemacs 文件树（见下文「目录树」），焦点仍留在打开的文件上。

## 目录

```
emacs-config/
├── early-init.el        包源（GNU/NonGNU/MELPA）、包目录、启动优化
├── init.el              入口，按顺序 require 下列模块
├── lisp/
│   ├── init-base.el        通用编辑体验（UTF-8、行号、备份、which-key）
│   ├── init-packages.el    插件清单与自动安装
│   ├── init-completion.el  corfu + cape + yasnippet
│   ├── init-tree.el        treemacs 目录树（C-c d 前缀，启动自动显示）
│   ├── init-markdown.el    Markdown 预览（C-c m 前缀，marked + 内嵌 WebKit）
│   ├── init-tools.el       verible / verilator / iverilog / gtkwave / ctags 封装
│   ├── init-hdl.el         verilog-mode / verilog-ts-mode / verilog-ext / VHDL / eglot / apheleia / flymake
│   └── init-vivado.el      Vivado 综合实现、xsim 仿真
├── elpa/                已安装插件（package-user-dir）
├── tree-sitter/         libtree-sitter-verilog.so（本地编译）
├── snippets/            yasnippet 模板（verilog-mode/）
├── markdown/            github.css（Markdown 预览样式，浅色/深色）
├── samples/             示例：blink.sv / tb_blink.sv / blink.xdc / synth.tcl
└── custom.el            M-x customize 的保存位置（首次保存时生成）
```

## 键位

| 键 | 命令 | 说明 |
|---|---|---|
| `C-c v e` | `vivado-elaborate` | 读入 + RTL 展开（`synth_design -rtl`），最快排错 |
| `C-c v s` | `vivado-synth` | 综合，输出 `util.rpt` / `timing.rpt` |
| `C-c v i` | `vivado-impl` | 综合 + opt/place/route，写 `post_route.dcp` |
| `C-c v b` | `vivado-bitstream` | 全流程 + `write_bitstream` |
| `C-c v t` | `vivado-run-tcl-file` | 用 Vivado batch 跑任意 Tcl |
| `C-c v r` | `vivado-run-tcl-region` | 跑选中区域的 Tcl |
| `C-c v x` | `vivado-xsim-run` | xvlog/xelab/xsim 仿真 |
| `C-c v p` / `C-c v g` | `vivado-open-project` / `vivado-open-gui` | 打开 .xpr / 启动 GUI |
| `C-c f l` | `fpga-verilator-lint` | verilator `--lint-only -Wall` |
| `C-c f i` | `fpga-iverilog-compile` | iverilog 语法检查（`-g2012`） |
| `C-c f v` | `fpga-verible-lint` | verible lint（风格 + 语法） |
| `C-c f f` | `fpga-verible-format-buffer` | verible 格式化当前缓冲 |
| `C-c f t` | `fpga-verible-syntax-tree` | 打印语法树 |
| `C-c f w` | `fpga-gtkwave` | 打开波形（.vcd/.fst/.ghw） |
| `C-c f g` | `fpga-ctags-generate` | 生成 TAGS |
| `C-c f p` | `fpga-copy-file-path` | 复制当前文件绝对路径（`C-u C-c f p` 复制所在目录） |
| `C-c d t` | `treemacs` | 打开/关闭左侧目录树（启动时已自动打开） |
| `C-c d f` | `treemacs-find-file` | 在树里定位当前文件 |
| `C-c d p` | `treemacs-add-and-display-current-project` | 把当前工程加进树并显示 |
| `C-c d s` | `treemacs-select-window` | 跳到目录树窗口 |
| `C-c d o` | `treemacs-select-directory` | 选任意目录作为根打开 |
| `C-c m p` | `fpga-markdown-preview` | Markdown 预览/刷新（内嵌 WebKit，保存自动刷新） |
| `C-c m e` | `fpga-markdown-export-html` | 导出同名 `.html`（样式内联，可单文件分享） |
| `C-c m o` | `fpga-markdown-open-browser` | 用外部浏览器打开预览页 |
| `C-c m a` | `fpga-markdown-autorefresh-mode` | 开关「保存自动刷新预览」 |
| `C-c h e` | `eglot-ensure` | 启动 verible 语言服务器 |
| `C-c h t` | `verilog-ts-mode` | 切到 tree-sitter 主模式 |
| `C-c h a` / `C-c h i` / `C-c h d` | `verilog-auto` / `verilog-auto-inst` / `verilog-diff-auto` | AUTO 例化与 diff |
| `C-c h s` | `fpga-verible-toggle-style` | Flymake 在「仅语法」/「全部风格规则」间切换 |
| `C-c t s` | `shell` | comint 终端（最省事，输出可选中复制） |
| `C-c t a` | `ansi-term` | 真终端，支持全屏 TUI（vivado/xsim/vtop） |
| `C-c t t` | `eat` | 纯 Elisp 终端模拟器（已装，全屏 + 中文友好） |
| `C-c t e` | `eshell` | 纯 Elisp shell，跨平台一致 |
| `C-c t v` | `vterm` | 原生 libvterm 终端（未装，需 apt/编译） |
| `C-c w` | `fpga-web` | 在 Emacs 缓冲区内用 WebKit 渲染网页 |
| `C-c W` | `fpga-web-dsh` | 打开本机 DSH Web 控制台（3080） |

Vivado 的报错（`ERROR: [Synth 8-439] ... [file.v:12]`）在 `*compilation*` 里可点击，
`M-x next-error`（或 `C-x \``）直接跳到出错行。

## 目录树

左侧常驻文件树用 `treemacs`：**打开 Emacs 就自动显示**（`C-c d t` 开关，`q` 关掉）。
启动时恢复上次的 workspace；第一次运行（还没有持久化记录）直接用当前文件所在的工程根，
没有文件就用启动目录，不再弹「Project root」询问。当前文件在主窗口，焦点不会被侧栏抢走。
守护进程（`--daemon`）下不在守护进程启动时开树，而是每个客户端 frame 建好后自动带上。

默认跟随当前文件（`treemacs-follow-mode`）、文件变动自动刷新、按 git 状态着色；
`.Xil/`、`xsim.dir/`、`*.jou`、`*.log`、`*.dcp` 等综合/仿真产物被隐藏
（规则在 `init-tree.el` 的 `fpga-treemacs-ignore-artifact-p`），工程目录不会一打开就上百个文件。
侧栏里 `TAB` 展开、`RET` 打开文件、`?` 看全部按键。

只是临时翻目录不必开侧栏，内置 dired 更快：`C-x C-j` 跳到当前文件所在目录，`i` 在光标处
插入子目录（同一个 buffer 里成树），`$` / `M-$` 折叠，`^` 回上级。

想恢复按需加载，把 `fpga-treemacs-start-on-boot` 设为 `nil`（`M-x customize-variable` 或写进
`custom.el`），之后第一次按 `C-c d t` 才加载 treemacs。

## Markdown 预览

打开 `.md` 后按 `C-c m p`，在用 Emacs 内嵌 WebKit 的右侧窗口里看 GitHub 风格渲染，
相当于 VSCode 的 `Ctrl+Shift+V`。转换器是 npm 的 `marked`（GFM：表格、任务列表、删除线），
样式在 `markdown/github.css`（浅色/深色跟随系统）。预览是**原地刷新**的：改完保存自动重渲染，
不会每按一次就新开一个缓冲。`C-c C-c p`（markdown-mode 自带 preview）也已被指到同一套标记/样式。

- 导出：`C-c m e` 生成同名 `.html`，CSS 内联，单文件可直接发人/打印
- 外部浏览器：`C-c m o`
- 关掉自动刷新：`C-c m a`；或全局 `(setq fpga-markdown-auto-refresh nil)`
- 转换器换 pandoc/cmark：`(setq fpga-markdown-command "pandoc -f gfm -t html5")`

依赖安装：`npm i -g marked`（已装）。没有 xwidget 的环境会自动退回外部浏览器。

## 已装插件

| 插件 | 来源 | 作用 |
|---|---|---|
| `verilog-mode` | Emacs 自带（2026-01 版） | 缩进、AUTO 例化/端口、关键字高亮、`verilog-lint` |
| `verilog-ext` | MELPA | 层次化 imenu、悬停、跳转、信号高亮、verible 集成 |
| `verilog-ts-mode` | MELPA | tree-sitter 主模式（语法库已本地编译） |
| `vhdl-mode` | Emacs 自带 | VHDL 主模式 |
| `vhdl-ext` / `vhdl-ts-mode` | MELPA | VHDL 增强 / tree-sitter |
| `eglot` | Emacs 自带 | LSP 客户端，配 `verible-verilog-ls` |
| `apheleia` | MELPA | 保存时自动格式化（`verible-verilog-format`） |
| `corfu` / `cape` | GNU ELPA | 补全前端 / 后端 |
| `treemacs` | MELPA | 侧边栏目录树（`C-c d` 前缀，自动隐藏 Vivado 产物） |
| `markdown-mode` | MELPA | Markdown 主模式；预览见 `init-markdown.el`（`C-c m` 前缀） |
| `yasnippet` | GNU ELPA | 模板（`snippets/verilog-mode/` 内有 mod/aff/tb/AUTOINST） |
| `flycheck`、`lsp-mode`、`hydra`、`rg`、`dash` 等 | MELPA | 上述插件的依赖 |

Flymake 实时检查用的是本配置自带的 **verible-verilog-lint** 后端
（`fpga-verible-flymake`，见 `init-hdl.el`），比 flycheck 轻，打开 `.sv/.v` 即生效。

**规则集默认是 `--ruleset=none`（只报语法错误）**：历史遗留/自动生成的代码里，verible 的全量风格规则
能报出上百条行尾空格、命名风格问题（实测 `Design_Top.v` 546 条），淹没有效信息。
需要看风格问题时：`C-c f v` 手动跑全量报告，或 `C-c h s` 把当前文件切成 `default` 规则集。

## 内嵌终端

`C-c t` 前缀下有 5 种终端，按需选一个：

| 按键 | 命令 | 适合 |
|---|---|---|
| `C-c t s` | `shell` | 跑 `ls` / `git` / `vivado -mode batch` 这类线性输出，输出可当普通文本选中、搜索 |
| `C-c t a` | `ansi-term` | 需要全屏 TUI（`vtop`、`htop`、交互式 `xsim`） |
| `C-c t t` | `eat` | 同 ansi-term 但纯 Elisp，渲染更稳、中文宽度处理更好 |
| `C-c t e` | `eshell` | 纯 Elisp，无外部 shell 依赖 |
| `C-c t v` | `vterm` | 最像 GNOME Terminal（需先装） |

工作目录会自动继承当前 buffer（比如在 `raw/src/top/Design_Top.v` 里按 `C-c t s` 就直接在该目录开 shell）。
在终端里跑 Vivado 流程：

```bash
source /tools/Xilinx/Vivado/2022.1/settings64.sh
vivado -mode batch -source synth.tcl
```

或直接在 Emacs 里用 `C-c v s` / `C-c v i`（走 compilation 缓冲，报错可 `next-error` 跳转），不必开终端。

> `M-x shell` 顶部若出现「无法设定终端进程组 / 此 shell 中无任务控制」，是 comint 不分配控制终端的正常提示，
> 不影响命令执行；需要完整 job control（`Ctrl-C`、前后台切换）就用 `C-c t a`（ansi-term）。
> 截图：![shell](../doc/images/emacs-terminal-shell.png)

## 内嵌浏览器（xwidget）

Emacs 31.1 已用 `--with-xwidgets` 重新配置并重装，`libwebkit2gtk-4.1` 由系统提供。
这是**真正的 WebKitGTK 渲染**（执行 JS，能显示 SPA），不是 eww 的文本浏览。

| 按键 | 命令 | 说明 |
|---|---|---|
| `C-c w` | `fpga-web` | 输入 URL，在 buffer 内渲染 |
| `C-c W` | `fpga-web-dsh` | 打开 `http://127.0.0.1:3080/`（DSH 控制台） |
| `M-x browse-url` 等 | — | `browse-url-browser-function` 已指向 xwidget |

![xwidget 渲染网页](../doc/images/emacs-xwidget-web.png)

说明：

- DSH 控制台带 token 鉴权，第一次打开会提示 `dsh web authentication required`；把浏览器地址栏里
  `http://127.0.0.1:3080/?token=...` 整条粘给 `C-c w` 即可（cookie 由 WebKit 自己保存）。
- 页面里的滚动/点击用 `xwidget-webkit-mode` 的按键（`C-v`/`M-v` 滚动、`C-c C-l` 重新加载、`r` 重载等）；
  `C-x C-s` 这类仍是 Emacs 的键。
- 需要一个能写 `~/.cache` 的正常会话；在受限沙箱里 WebKit 会起不来。

## 命令面板 / 全局搜索（VS Code 风格）

`vertico` + `orderless` + `marginalia` + `consult` 已安装（`lisp/init-minibuffer.el`）：

| 按键 | 作用 | VS Code 对应 |
|---|---|---|
| `C-S-p` / `C-c p` / `M-x` | 命令面板（乱序模糊匹配 + 注释） | `Ctrl+Shift+P` |
| `C-c s` | 全项目 ripgrep 搜索 | `Ctrl+Shift+F` |
| `C-c i` | 本文件符号（函数/模块/信号） | `Ctrl+Shift+O` |
| `C-x b` | 缓冲 + 最近文件 + 书签 | `Ctrl+P` |
| `C-c o` | 跳到 flymake 诊断 | 问题面板 |
| `M-.`（面板内） | 预览候选 | — |

## DeepSeek Harness 集成

有两条路，**优先用 agent-shell**（ACP，界面最完整）。

### 1. agent-shell（ACP，推荐）

[xenodium/agent-shell](https://github.com/xenodium/agent-shell) 已内置 DeepSeek Harness 配置：
`agent-shell-deepseek-acp-command = ("dsh" "--profile" "acp")`，即
agent-shell ⇄ `dsh acp`（stdio JSON-RPC / ACP v1）⇄ DSH agent。

| 按键 | 命令 | 说明 |
|---|---|---|
| `C-c a s` | `fpga-dsh-agent` | 启动 DeepSeek Harness agent shell |
| `M-x agent-shell` | — | 选择任意已装 agent（含 DeepSeek） |

自带能力：工具调用卡片、权限审批、diff 展示、会话列表/恢复、MCP 服务器、
斜杠命令、文件/图片附件、多 agent 切换。配置在 `lisp/init-agent-shell.el`。

**模型路由与认证**：随附 acp profile 默认用 `deepseek-official` 路由（必须 `DEEPSEEK_API_KEY`）。
若只有网页登录凭据，可用 `deepseek-account` 路由的模型——本配置在会话 `init-finished` 时
自动切到名字含 `fpga-dsh-model-label`（默认 `V4.1-Flash`，便宜）的模型，方式是把 agent
自报的选项 `:value` 原样回传，不猜类型。

| 命令 | 作用 |
|---|---|
| `M-x fpga-dsh-models` | 列出当前会话可用模型（名称 + 值） |
| `M-x fpga-dsh-prefer-account-model` | 立刻切到 `fpga-dsh-model-label` 指定的模型 |
| `(setq fpga-dsh-model-label "V4-Pro")` | 改用更强的 V4-Pro（更贵） |

若要用官方 API 路由，则 `export DEEPSEEK_API_KEY=sk-...` 后**重启 Emacs**（dsh 只读启动环境），
或设 `agent-shell-deepseek-authentication`。

### 2. headless REPL（`init-dsh.el`，轻量/可脚本化）

| 按键 | 命令 | 说明 |
|---|---|---|
| `C-c a a` | `dsh-shell` | **agent 交互缓冲**：`» ` 后输入任务，回车执行；多轮自动续同一会话 |
| `C-c a p` | `dsh-ask` | 一次性提问（沿用 *dsh* 会话） |
| `C-c a e` | `dsh-ask-region` | 把选中代码交给 dsh 解释/审查 |
| `C-c a t` | `dsh-tui` | 把 dsh 自带全屏 TUI 放进终端缓冲（默认 **eat**，`C-u` 前缀 = `--resume`，`C-c a T` = 工程根目录） |

实现方式：`dsh headless --json -`，任务走 stdin，stdout 的 NDJSON 事件
（`session` / `thinking` / `text` / `final` / `error`）被解析后流式写进缓冲；
`session` 事件里的 `sessionId` 被记住，下一轮自动加 `--session-id` 续接对话。

`*dsh*` 缓冲里：`C-c C-k` 中止当前轮，`C-c C-n` 下一轮开新会话。

**TUI 后端**：`dsh-tui-backend` 可选 `eat`（默认，CJK 宽字符/真彩色最稳）、`vterm`（需
`libvterm-dev`）、`term`（ansi-term，宽字符支持弱，排版容易错位）。

> **认证注意**：随附的 headless profile **不使用 GUI 里保存的登录凭据**，只认
> `DEEPSEEK_API_KEY`（启动环境 / 当前目录 `.env` / `$DSH_HOME/.env`）。
> 本机已按官方建议在 `$DSH_HOME/profiles/headless/cordis.patch.yml` 里恢复
> `credentials` / `authorization` / `deepseek-account` 三行，并把默认模型改成
> `deepseek-account` 路由，所以 `C-c a a` 直接复用网页登录的账号凭据，不需要 API key。
> token 过期时会报 `ACCOUNT_SIGN_IN_REQUIRED`，去网页重新登录即可；想回到随附行为就把该文件恢复成 `[]`。

## 外部工具

| 工具 | 位置 | 用途 |
|---|---|---|
| verible | `../tools/verible/bin` | lint / format / 语言服务器 / 语法树 |
| verilator | `/usr/bin/verilator` | lint（含时序、宽度检查） |
| iverilog | `/usr/bin/iverilog` | 快速语法检查与仿真 |
| gtkwave | `/usr/bin/gtkwave` | 看波形 |
| ctags | `/usr/bin/ctags` | TAGS |
| Vivado | `/tools/Xilinx/Vivado/2022.1`（默认） | 综合 / 实现 / 比特流 / xsim |

Vivado 版本可在配置里改：`M-x customize-group RET fpga-vivado`，
或直接在 `custom.el` 里写：

```elisp
(setq vivado-executable "/opt/Xilinx/2026.1/Vivado/bin/vivado")
(setq vivado-default-part "xc7z020clg484-1")   ; 改成你的器件
```

`settings64.sh` 会由可执行文件路径自动推断（`../settings64.sh`），命令统一用
`bash -lc 'source ...; vivado -mode batch ...'` 执行，不需要先手动 source 环境。

## 包管理

```elisp
M-x fpga-ensure-packages   ; 安装缺失插件
C-u M-x fpga-ensure-packages ; 先刷新索引再安装
M-x list-packages          ; 浏览/升级
```

## 排错

| 现象 | 处理 |
|---|---|
| 启动时卡在 “Contacting host: melpa.org” | 首次会拉索引；离线时配置会跳过安装并继续启动 |
| `Symbol's value as variable is void: compilation-error-regexp-alist-alist` | 已在 `init-tools.el` / `init-vivado.el` 顶部 `(require 'compile)`，若你自己改配置需保持 |
| `Verilog-ext only works with 'verilog-mode'...` | `verilog-ext-mode` 是 buffer-local，只能在 verilog 缓冲区里开（本配置已在 hook 中处理） |
| tree-sitter 报找不到 verilog 语法 | 语法库应在 `tree-sitter/libtree-sitter-verilog.so`；重建见 [doc/emacs-fpga-plugins.md](../doc/emacs-fpga-plugins.md) |
| Flymake 没有诊断 | 确认 `verible-verilog-lint` 在 PATH（启动器已处理），`M-x flymake-start` 重试 |
| Vivado 报 `No write access right to .../XilinxTclStore` | 只是 Tcl Store 回退到安装目录，不影响综合 |

## 示例

```bash
cd samples
# Emacs 内：打开 blink.sv → C-c v s 综合 → C-c v i 实现 → C-c v b 出比特流
# 命令行等价物
source /tools/Xilinx/Vivado/2022.1/settings64.sh
vivado -mode batch -source synth.tcl
```
