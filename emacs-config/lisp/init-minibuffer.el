;;; init-minibuffer.el --- VS Code 式命令面板（vertico 栈） -*- lexical-binding: t; -*-
;;
;; Emacs 本来就有命令面板：M-x（execute-extended-command）。
;; 这套配置把它变成 VS Code Ctrl+Shift+P 的体验：
;;   * vertico   竖直候选列表（替代默认的 *Completions* 缓冲）
;;   * orderless 乱序/模糊匹配（"mv in" 能匹配 "make-vector"）
;;   * marginalia 候选旁加注释（命令的按键、函数的文档首行）
;;   * consult   把搜索类命令升级成带预览的面板：
;;         consult-line      当前文件内搜索
;;         consult-imenu     本文件的函数/模块/信号（Verilog 也能用）
;;         consult-ripgrep   全项目 grep（ripgrep）
;;         consult-buffer    缓冲 + 最近文件 + 书签
;;         consult-flymake   跳到当前诊断
;;
;;; Code:

;;; ---------------------------------------------------------------- vertico
(when (require 'vertico nil t)
  (vertico-mode 1)
  (setq vertico-count 15
        vertico-cycle t
        vertico-resize t)
  ;; 候选里显示行号/图标等更紧凑
  (setq vertico-scroll-margin 2))

;;; ---------------------------------------------------------------- orderless
(when (require 'orderless nil t)
  (setq completion-styles '(orderless basic)
        completion-category-overrides '((file (styles basic partial-completion)))
        orderless-component-separator #'orderless-escapable-split-on-space)
  ;; 空格分隔的多个词可乱序匹配；"!abc" 表示排除
  (setq completion-ignore-case t
        read-file-name-completion-ignore-case t))

;;; ---------------------------------------------------------------- marginalia
(when (require 'marginalia nil t)
  (marginalia-mode 1))

;;; ---------------------------------------------------------------- consult
(when (require 'consult nil t)
  (setq consult-preview-key "M-.")      ; M-. 预览，避免每次移动都预览
  (setq consult-narrow-key "<")         ; M-x 里按 "< 键" 缩小到某个类别
  (setq consult-async-min-input 2)
  (define-key global-map (kbd "C-x b") #'consult-buffer)
  ;; 想用 consult-line 取代默认 isearch 的话，自己打开这一行：
  ;; (define-key global-map (kbd "C-s") #'consult-line)
  (define-key global-map (kbd "C-c s") #'consult-ripgrep)
  (define-key global-map (kbd "C-c i") #'consult-imenu)
  (define-key global-map (kbd "C-c o") #'consult-flymake))

;;; ---------------------------------------------------------------- 命令面板
;; VS Code 的 Ctrl+Shift+P：GUI 下 Emacs 能区分 C-S-p；终端里可能退化成 C-p，
;; 所以额外提供 M-x 这个永远可用的入口。
(define-key global-map (kbd "C-S-p") #'execute-extended-command)
(define-key global-map (kbd "C-c p") #'execute-extended-command)

;; 让 M-x 记录使用频率，常用命令浮到前面（savehist 已在 init-base 打开）
(with-eval-after-load 'savehist
  (add-to-list 'savehist-additional-variables 'extended-command-history))

(provide 'init-minibuffer)
;;; init-minibuffer.el ends here
