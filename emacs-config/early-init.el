;;; early-init.el --- FPGA/Verilog 工作环境（Emacs 31.1） -*- lexical-binding: t; -*-
;;
;; 本配置完全独立于 ~/.emacs.d（Spacemacs）与 ~/.config/emacs（Doom）。
;; 启动方式：
;;   /home/lcp/LCP_LAB_0/veri-emacs/AppEmacs/bin/fpga-emacs
;; 等价于：
;;   emacs --init-directory=/home/lcp/LCP_LAB_0/veri-emacs/emacs-config
;;
;;; Code:

;; 包目录放在本配置内，实现“自带电池”的可迁移环境
(setq package-user-dir (expand-file-name "elpa" user-emacs-directory))

(setq package-archives
      '(("gnu"    . "https://elpa.gnu.org/packages/")
        ("nongnu" . "https://elpa.nongnu.org/nongnu/")
        ("melpa"  . "https://melpa.org/packages/")))

;; GNU ELPA 优先，避免同名包被 MELPA 版本覆盖
(setq package-archive-priorities
      '(("gnu" . 40) ("nongnu" . 30) ("melpa" . 20)))

;; 安装后自动原生编译（本 Emacs 已带 libgccjit）
(setq package-native-compile t)
(setq native-comp-async-report-warnings-errors 'silent)

;; 启动提速
(setq gc-cons-threshold (* 256 1024 1024)
      read-process-output-max (* 1024 1024)
      inhibit-startup-screen t
      initial-scratch-message nil
      inhibit-startup-echo-area-message user-login-name
      ring-bell-function 'ignore)

;; 自定义变量单独存盘
(setq custom-file (expand-file-name "custom.el" user-emacs-directory))

;;; early-init.el ends here
