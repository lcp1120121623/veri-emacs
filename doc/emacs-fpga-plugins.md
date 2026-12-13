# Emacs 31.1 的 FPGA / Verilog / SystemVerilog / Vivado 插件配置

> 在上一份 [`emacs-31.1-install-from-source.md`](emacs-31.1-install-from-source.md) 编译好的
> `AppEmacs` 之上，追加 HDL 开发环境。
> 记录时间：2026-12-13　主机：`lcp-MS`

---

## 1. 设计原则：配置完全隔离

机器上已有两套第三方配置：

| 路径 | 内容 |
|---|---|
| `~/.emacs.d` | Spacemacs（core/、layers、CHANGELOG 等） |
| `~/.config/emacs` | Doom 风格（modules、profiles、lisp） |

新装的 Emacs 31.1 若直接用 `~/.emacs.d`，会被 Spacemacs 接管，而 Spacemacs 尚未支持 31。
因此本配置使用 **独立 init 目录 + 独立包目录**，靠 Emacs 29+ 的 `--init-directory` 加载：

```bash
emacs --init-directory=~/LCP_LAB_0/veri-emacs/emacs-config
```

* 不读不写 `~/.emacs.d`、`~/.config/emacs`；
* 插件装在 `emacs-config/elpa/`，整体可打包迁移；
* 启动器：`AppEmacs/bin/fpga-emacs`（顺带把 verible 加进 `PATH`）。

---

## 2. 安装了哪些插件

ESL 相关插件来自 MELPA / GNU ELPA / NonGNU ELPA（三源均可达；GNU 优先级更高，避免被 MELPA 同名包覆盖）。

| 插件 | 版本 | 来源 | 作用 |
|---|---|---|---|
| `verilog-mode` | Emacs 31.1 自带 2026-01-18 | 内置 | 缩进、AUTO 例化/端口/参数、`verilog-lint`、SystemVerilog 关键字 |
| `verilog-ext` | 20261116.2333 | MELPA | 层次化 imenu（Top/Always/Localparams…）、悬停、定义跳转、信号高亮、verible 集成 |
| `verilog-ts-mode` | 20261116.2329 | MELPA | tree-sitter 版 Verilog/SV 主模式 |
| `vhdl-mode` | Emacs 31.1 自带 | 内置 | VHDL 主模式 |
| `vhdl-ext` | 20261114.1717 | MELPA | VHDL 增强 |
| `vhdl-ts-mode` | 20261114.1648 | MELPA | tree-sitter 版 VHDL |
| `eglot` | Emacs 31.1 自带 | 内置 | LSP 客户端，接 `verible-verilog-ls` |
| `apheleia` | 20261209.2036 | MELPA | 保存时用 `verible-verilog-format` 格式化 |
| `corfu` | 2.16 | GNU ELPA | 补全前端（2 字符自动弹出） |
| `cape` | 2.10 | GNU ELPA | 补全后端（dabbrev / 文件路径） |
| `yasnippet` | 0.14.3 | GNU ELPA | 模板，自带 `mod` / `aff` / `tb` / `ai` 四个 |
| `lsp-mode` `flycheck` `hydra` `rg` `dash` `s` `f` `ht` `spinner` `lv` `markdown-mode` `async` `wgrep` | — | MELPA | 上述插件的依赖（共 21 个包） |

说明：
* **lsp-mode / flycheck 只是 verilog-ext 的硬依赖**，本配置实际使用内置的 **eglot + flymake**，未启用 lsp-mode；
* 语言服务器可选：`C-c h e` 启动 `verible-verilog-ls`（补全/跳转/诊断），不启动也能正常编辑；
* `verilog-mode` 的 AUTO 功能（`C-c h a`、`C-c h i`）在经典模式下最完整，所以 tree-sitter 模式默认关闭，
  用 `C-c h t` 单文件切换；想全局默认，把 `fpga-use-tree-sitter-mode` 设为 `t`。

---

## 3. 外部工具链

| 工具 | 版本 / 位置 | 说明 |
|---|---|---|
| Verible | `v0.0-4318-g18044dc8`（17 MB 静态包）→ `tools/verible/bin` | lint / format / LSP / 语法树，**无需 sudo** |
| verilator | `/usr/bin/verilator`（系统自带） | `--lint-only -Wall --timing` |
| iverilog | `/usr/bin/iverilog` | `-g2012` 语法检查、快速仿真 |
| GTKWave | `/usr/bin/gtkwave` | 看波形 |
| ctags | `/usr/bin/ctags` | TAGS |
| Vivado | `/tools/Xilinx/Vivado/2022.1`（默认） | 另有 `/opt/Xilinx/2026.1`、`~/bin/vivado`（Docker 2018.3）可选 |

### tree-sitter 语法库是本地编译的

系统 `libtree-sitter` 只有 0.20.8，MELPA 的 grammar 未必兼容，所以直接让 Emacs 编译：

```bash
emacs --batch --init-directory=~/LCP_LAB_0/veri-emacs/emacs-config \
  --eval '(progn (require (quote treesit))
                 (add-to-list (quote treesit-language-source-alist)
                              (quote (verilog "https://github.com/tree-sitter/tree-sitter-verilog" "master" "src")))
                 (treesit-install-language-grammar (quote verilog)))'
```

产物：`emacs-config/tree-sitter/libtree-sitter-verilog.so`（ABI 13，与 0.20.8 运行时兼容），
由 `init-hdl.el` 里的 `treesit-extra-load-path` 加载。

---

## 4. 配置结构

```
emacs-config/
├── early-init.el          包源、包目录、启动优化、custom-file
├── init.el                入口
├── lisp/
│   ├── init-base.el       UTF-8、行号、备份、which-key、savehist…
│   ├── init-packages.el   插件清单 + 缺失自动安装（fpga-ensure-packages）
│   ├── init-completion.el corfu/cape/yasnippet
│   ├── init-tools.el      verible/verilator/iverilog/gtkwave/ctags + 错误正则
│   ├── init-hdl.el        verilog-mode 参数、文件后缀映射、verilog-ext、flymake 后端、eglot、apheleia
│   └── init-vivado.el     Vivado 综合/实现/比特流、xsim、Tcl、GUI
├── elpa/                  57 MB 插件
├── tree-sitter/           语法库
├── snippets/verilog-mode/ mod / aff / tb / ai
├── samples/               blink.sv、tb_blink.sv、blink.xdc、synth.tcl
└── README.md              使用手册
```

文件后缀映射：

| 后缀 | 主模式 |
|---|---|
| `.sv .svh .svi .v .vh .vg .vams` | `verilog-mode`（`fpga-use-tree-sitter-mode` 为 t 时用 `verilog-ts-mode`） |
| `.vhd .vhdl .vho` | `vhdl-mode` |
| `.xdc .sdc .tcl .do` | `tcl-mode`（约束与 Vivado 脚本） |

---

## 5. 键位总表

| 键 | 命令 |
|---|---|
| `C-c v e / s / i / b` | elaborate / synth / impl / bitstream |
| `C-c v t / r` | 跑 Tcl 文件 / 跑选中区域 |
| `C-c v x` | xsim 仿真（xvlog→xelab→xsim） |
| `C-c v p / g` | 打开 .xpr 工程 / 启动 Vivado GUI |
| `C-c f l / i / v` | verilator lint / iverilog 检查 / verible lint |
| `C-c f f / t` | verible 格式化 / 打印语法树 |
| `C-c f w / g` | GTKWave / 生成 TAGS |
| `C-c h e / t` | eglot（verible LS）/ 切换 tree-sitter 模式 |
| `C-c h a / i / d` | `verilog-auto` / `verilog-auto-inst` / `verilog-diff-auto` |
| `C-c h s` | 切换 Flymake 的 verible 规则集（none ↔ default） |

---

## 6. Vivado 集成做了哪些事

1. **自动探测环境**：从 `vivado-executable` 推出 `../settings64.sh`，命令用
   `bash -lc 'source settings64.sh; vivado -mode batch -nojournal -nolog -notrace -source x.tcl'` 执行，
   不需要先手工 source；
2. **生成 Tcl**：`read_verilog -sv` → `synth_design -top/-part` →（可选）`opt/place/route` →
   `write_checkpoint` / `write_bitstream` → `report_utilization` / `report_timing_summary`；
3. **报错可点击**：新增 `compilation-error-regexp-alist` 条目，解析
   `ERROR: [Synth 8-439] ... [/path/file.v:12]`，`M-x next-error` 直接跳到源码行；
   同时注册 verilator（`%Error: file:line:col:`）与 verible（`file:line:col-endcol:`）两种格式；
4. **xsim**：`xvlog -sv` → `xelab -debug typical` → `xsim -R`，结束后 `C-c f w` 看 GTKWave；
5. 器件与顶层可用 `M-x customize-group RET fpga-vivado` 设置（`vivado-default-part` 默认
   `xc7z020clg484-1`，**请按实际开发板修改**）。

---

## 7. 验证记录

| 检查项 | 结果 |
|---|---|
| 配置加载（`emacs --batch -l init.el`） | 无 error / 无 warning |
| `blink.sv` 主模式 | `verilog-mode`，`verilog-ext-mode` 已开 |
| Flymake | 后端 `fpga-verible-flymake` 生效；`blink.sv` 报 1 条风格告警（localparam 命名），残缺文件报 2 条语法错并定位到字符区间 |
| imenu | `("*Rescan*" "*Always blocks*" "*Localparams*" "*Top*")` |
| 格式化 | 一行压扁的 `module m(input logic a,output logic b);assign b=a;endmodule` → 规范多行缩进 |
| eglot | `verilog-mode → ("verible-verilog-ls")` |
| apheleia | `verilog-mode → verible-verilog-format` |
| 编译错误正则 | Vivado / verible / verilator 三种样例行全部 MATCH |
| **真实 Vivado 综合** | `C-c v e`（`synth_design -rtl -top blink -part xc7z020clg484-1`）通过，19.9 s，`0 Errors` |
| 截图 | ![GUI](images/emacs-fpga-gui.png) 模式行显示 `(Verilog vX , Flymake[0 1] yas WK Apheleia ElDoc)` |
| 真实工程 `JZ501_40PC/raw/src/top/Design_Top.v`（1462 行） | `verilog-mode` + `verilog-ext`，imenu 为 Instances/Generates/Assigns；Flymake 默认 `--ruleset=none` 下 0 条（全量风格规则为 546 条，故默认关闭，见 §10） |

---

## 8. 从零复现

```bash
D=~/LCP_LAB_0/veri-emacs/emacs-config

# 1) 插件（首次启动会自动装；也可手动触发）
emacs --batch --init-directory=$D -l $D/lisp/init-packages.el

# 2) tree-sitter 语法库（见 §3）

# 3) verible
mkdir -p ~/LCP_LAB_0/veri-emacs/tools && cd ~/LCP_LAB_0/veri-emacs/tools
TAG=v0.0-4318-g18044dc8
curl -L -o verible.tar.gz https://github.com/chipsalliance/verible/releases/download/$TAG/verible-$TAG-linux-static-x86_64.tar.gz
tar xzf verible.tar.gz && mv verible-$TAG verible && rm verible.tar.gz

# 4) 启动
~/LCP_LAB_0/veri-emacs/AppEmacs/bin/fpga-emacs ~/LCP_LAB_0/veri-emacs/emacs-config/samples/blink.sv
```

---

## 9. 排错

| 现象 | 原因 / 处理 |
|---|---|
| `Symbol's value as variable is void: compilation-error-regexp-alist-alist` | 修改错误正则前 `compile.el` 未加载；`init-tools.el`/`init-vivado.el` 顶部已加 `(require 'compile)` |
| `Verilog-ext only works with 'verilog-mode' or 'verilog-ts-mode'` | `verilog-ext-mode` 是 buffer-local 且校验主模式，不能全局开；本配置在 `fpga/hdl-hook` 里按主模式启用 |
| 启动时长时间 `Contacting host: melpa.org` | 首次拉索引；之后读缓存。离线环境下配置会跳过安装继续启动 |
| `treesit-language-available-p 'verilog` 为 nil | 语法库路径不对；确认 `tree-sitter/libtree-sitter-verilog.so` 存在且 `treesit-extra-load-path` 含该目录 |
| Flymake 无诊断 | `verible-verilog-lint` 不在 PATH；用 `fpga-emacs` 启动（会自动加 `tools/verible/bin`） |
| `No write access right to .../XilinxTclStore` | Vivado 的 Tcl Store 回退到安装目录，不影响综合 |
| 综合报 `Part not found` | 改 `vivado-default-part` 为实际器件 |

---

## 10. 已知限制

* 默认器件 `xc7z020clg484-1` 只是占位，首次综合请改成你的板卡型号；
* `verilog-ts-mode` 默认不启用（AUTO 功能在经典模式更完整），语法高亮如需 tree-sitter 用 `C-c h t`；
* lsp-mode 仅为依赖安装，未启用；LSP 走 eglot + verible；
* Vivado 集成按 2022.1 验证；`/opt/Xilinx/2026.1` 只需改 `vivado-executable` 即可切换；
* GUI 截图里的 Flymake 计数 `[0 1]` 表示 0 error / 1 warning，来自 verible 的命名规范检查。
