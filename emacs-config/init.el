;;; init.el --- FPGA/Verilog Emacs 入口 -*- lexical-binding: t; -*-
;;
;; 模块划分：
;;   init-base       通用编辑体验
;;   init-packages   package.el 与插件安装
;;   init-completion corfu/cape 补全
;;   init-tree       treemacs 目录树侧边栏
;;   init-markdown   Markdown 预览（marked + 内嵌 WebKit）
;;   init-tools      外部工具封装（verible/verilator/iverilog/gtkwave）
;;   init-hdl        verilog-mode / verilog-ts-mode / verilog-ext / VHDL
;;   init-vivado     Vivado / xsim 集成
;;
;;; Code:

(add-to-list 'load-path (expand-file-name "lisp" user-emacs-directory))

(require 'init-base)
(require 'init-packages)
(require 'init-completion)
(require 'init-minibuffer)
(require 'init-tree)
(require 'init-markdown)
(require 'init-terminal)
(require 'init-web)
(require 'init-tools)
(require 'init-hdl)
(require 'init-vivado)
(require 'init-dsh)
(require 'init-agent-shell)

(when (file-exists-p custom-file)
  (load custom-file :no-error))

;;; init.el ends here
