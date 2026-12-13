;;; init-packages.el --- package.el 与插件安装 -*- lexical-binding: t; -*-
;;
;; 首次启动会联网拉取 GNU ELPA / NonGNU ELPA / MELPA 索引并安装缺失插件；
;; 之后启动只做 package-installed-p 检查，不联网。
;;
;;; Code:

(require 'package)
(setq package-check-signature 'allow-unsigned)   ; MELPA 包未签名
(package-initialize)

(unless package-archive-contents
  (condition-case err
      (progn
        (message "首次运行：正在获取包索引 ...")
        (package-refresh-contents))
    (error (message "获取包索引失败（离线？）：%s" (error-message-string err)))))

;; ---------------------------------------------------------------------------
;; HDL / FPGA 相关插件
;; ---------------------------------------------------------------------------
;; verilog-mode 与 vhdl-mode 是 Emacs 自带（无需安装），已是最新 2026-01 版。
;;
;;  MELPA:
;;   verilog-ext       SystemVerilog 增强：层次化 imenu、悬停、例化模板、跳转、
;;                     信号高亮、自动例化端口补全等（依赖 lsp-mode/flycheck/apheleia 等）
;;   verilog-ts-mode   tree-sitter 版 Verilog/SystemVerilog 主模式
;;   vhdl-ext          VHDL 增强（同类功能）
;;   vhdl-ts-mode      tree-sitter 版 VHDL 主模式
;;   apheleia         保存时调用 verible-verilog-format 自动格式化
;;   corfu / cape     补全前端与后端
;;   treemacs         目录树侧边栏（键位见 init-tree.el，C-c d 前缀）
;;   markdown-mode    Markdown 主模式与渲染（预览见 init-markdown.el）
;;  GNU ELPA / NonGNU ELPA:
;;   yasnippet        verilog-ext 的模板依赖
(defvar fpga-required-packages
  '(verilog-ext
    verilog-ts-mode
    vhdl-ext
    vhdl-ts-mode
    apheleia
    corfu
    cape
    yasnippet
    eat
    acp
    agent-shell
    treemacs
    markdown-mode)
  "需要安装的插件列表。")

(defun fpga-ensure-packages (&optional refresh)
  "安装 fpga-required-packages 中尚未安装的插件。
带前缀参数 REFRESH（C-u）时强制重新获取包索引；脚本/批处理中可用
\\='refresh 显式传入。启动时仅在索引缺失（首次运行）才联网。"
  (interactive "P")
  (when (or refresh (not package-archive-contents))
    (package-refresh-contents))
  (dolist (pkg fpga-required-packages)
    (unless (package-installed-p pkg)
      (message "正在安装 %s ..." pkg)
      (condition-case err
          (package-install pkg)
        (error (message "安装 %s 失败：%s" pkg (error-message-string err)))))))

(fpga-ensure-packages)

(provide 'init-packages)
;;; init-packages.el ends here
