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

;;; 复制「文件:行号」到系统剪贴板
;;   GUI 帧走 Emacs 内建的 X selection（无需 xclip）；
;;   -nw 终端帧走 OSC 52（Emacs 31 内置，需终端支持 setSelection；
;;   tmux 里另需 `set -g set-clipboard on`，>=3.3 再加 allow-passthrough on）。
;;   kill-new 同时写 kill ring，所以 C-y 仍可用。
(defun lcp/--file-location (style)
  "按 STYLE 生成当前位置串：abs / pos / rel / base。"
  (let* ((file (or (buffer-file-name) (user-error "buffer 未关联文件")))
         (line (line-number-at-pos))
         (col  (1+ (current-column)))
         (root (when-let* ((prj (ignore-errors (project-current nil))))
                 (project-root prj))))
    (pcase style
      ('abs  (format "%s:%d" file line))
      ('pos  (format "%s:%d:%d" file line col))
      ('rel  (if root
                 (format "%s:%d" (file-relative-name file root) line)
               (format "%s:%d" file line)))
      ('base (format "%s:%d" (file-name-nondirectory file) line)))))

(defun lcp/copy-file-line (&optional arg)
  "把「文件:行号」放进系统剪贴板。
无前缀       → /abs/path/file.sv:123
C-u          → 带列号 file.sv:123:45
C-u C-u      → 相对工程根（不在工程内则退回绝对路径）
C-u C-u C-u  → 仅文件名:行
有选中区域时，位置行之后再附上选中的代码。"
  (interactive "P")
  (let* ((n    (prefix-numeric-value arg))
         (loc  (lcp/--file-location (pcase n (4 'pos) (16 'rel) (64 'base) (_ 'abs))))
         (beg  (and (use-region-p) (region-beginning)))
         (end  (and (use-region-p) (region-end)))
         (text (if beg
                   (concat loc "\n" (buffer-substring-no-properties beg end))
                 loc)))
    (kill-new text)
    (message "复制: %s%s" loc (if beg "（含选中代码）" ""))))

(global-set-key (kbd "C-c l") #'lcp/copy-file-line)

(provide 'init-base)
;;; init-base.el ends here
