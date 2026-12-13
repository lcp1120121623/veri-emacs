;;; init-terminal.el --- Emacs 内嵌终端 -*- lexical-binding: t; -*-
;;
;; 四种选择，按"真实终端程度"排序：
;;   eat     纯 Elisp 终端模拟器（已安装，无需编译），支持全屏 TUI
;;   vterm   基于 libvterm 的原生终端（可选，需 libvterm-dev + cmake 编译）
;;   term    Emacs 自带，支持全屏 TUI（ncurses 程序）
;;   shell   自带，简单命令与编译场景最省事
;;   eshell  自带，纯 Elisp，跨平台一致
;;
;; 按键统一在 C-c t：
;;   C-c t t  eat        C-c t v  vterm(可选)
;;   C-c t a  ansi-term  C-c t s  shell      C-c t e  eshell
;;
;;; Code:

(require 'shell)
(require 'term)
(require 'eat nil t)

;; bash 作为统一 shell，保证 source settings64.sh 之类的语法可用
(setq shell-file-name "/bin/bash"
      explicit-shell-file-name "/bin/bash"
      shell-command-switch "-c")

(with-eval-after-load 'eat
  ;; 退出 shell 时自动关闭终端缓冲
  (setq eat-kill-buffer-on-exit t
        eat-term-scrollback-size (* 1024 1024)     ; 1M 行回滚，Vivado 日志很长
        eat-enable-kill-from-terminal t
        eat-enable-yank-to-terminal t))

(defun fpga-terminal (&optional arg)
  "打开 eat 终端（工作目录继承当前 buffer；ARG 非 nil 时新建会话）。

在终端里可以直接跑 Vivado 流程：

  source /tools/Xilinx/Vivado/2022.1/settings64.sh
  vivado -mode batch -source synth.tcl"
  (interactive "P")
  (cond ((fboundp 'eat) (eat arg))
        ((fboundp 'vterm) (vterm))
        (t (ansi-term "/bin/bash"))))

(defun fpga-vterm ()
  "打开 vterm（需先安装：sudo apt install libvterm-dev，再 M-x package-install RET vterm）。"
  (interactive)
  (if (fboundp 'vterm)
      (vterm)
    (user-error "vterm 未安装：sudo apt install libvterm-dev cmake，然后 M-x package-install RET vterm")))

(defvar fpga-terminal-map (make-sparse-keymap) "终端相关前缀键。")
(define-key fpga-terminal-map (kbd "t") #'fpga-terminal)
(define-key fpga-terminal-map (kbd "v") #'fpga-vterm)
(define-key fpga-terminal-map (kbd "a") #'ansi-term)
(define-key fpga-terminal-map (kbd "s") #'shell)
(define-key fpga-terminal-map (kbd "e") #'eshell)
(global-set-key (kbd "C-c t") fpga-terminal-map)

(provide 'init-terminal)
;;; init-terminal.el ends here
