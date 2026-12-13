;;; init-base.el --- 通用编辑体验 -*- lexical-binding: t; -*-
;;; Code:

;;; 编码：源码/日志中常有中文路径
(set-language-environment "UTF-8")
(prefer-coding-system 'utf-8-unix)
(set-terminal-coding-system 'utf-8-unix)
(set-keyboard-coding-system 'utf-8-unix)
(set-clipboard-coding-system 'utf-8-unix)

(setq-default
 indent-tabs-mode nil
 tab-width 4
 fill-column 80
 sentence-end-double-space nil
 create-lockfiles nil
 ;; 备份
 backup-by-copying t
 version-control t
 kept-new-versions 5
 kept-old-versions 2
 delete-old-versions t
 ;; 滚动更顺滑
 scroll-conservatively 101
 scroll-margin 2)

;;; 基础交互
(delete-selection-mode 1)
(electric-pair-mode 1)
(show-paren-mode 1)
(save-place-mode 1)
(savehist-mode 1)
(recentf-mode 1)
(global-auto-revert-mode 1)
(column-number-mode 1)
(fset 'yes-or-no-p 'y-or-n-p)

(when (display-graphic-p)
  (tool-bar-mode -1)
  (scroll-bar-mode -1))

;;; 编程模式通用
(add-hook 'prog-mode-hook #'display-line-numbers-mode)
(add-hook 'prog-mode-hook #'subword-mode)

;; Emacs 30+ 自带 which-key
(when (require 'which-key nil t)
  (which-key-mode 1))

(setq recentf-max-saved-items 200)

(provide 'init-base)
;;; init-base.el ends here
