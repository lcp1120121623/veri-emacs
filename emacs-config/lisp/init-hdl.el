;;; init-hdl.el --- Verilog / SystemVerilog / VHDL -*- lexical-binding: t; -*-
;;
;; 说明：
;;  * verilog-mode / vhdl-mode 是 Emacs 31.1 自带（verilog-mode 2026-01 版），
;;    提供 AUTO 例化、缩进、端口对齐、关键字高亮等核心能力；
;;  * verilog-ext 在其上增加层次化 imenu、悬停、跳转、信号高亮、verible 集成等；
;;  * verilog-ts-mode 提供 tree-sitter 解析（本配置已编译 libtree-sitter-verilog.so），
;;    默认不启用（AUTO 相关功能在经典 verilog-mode 中更完整），可用 C-c h t 切换。
;;
;;; Code:

(require 'verilog-mode)
(require 'vhdl-mode nil t)
(require 'flymake)

;; ---------------------------------------------------------------------------
;; tree-sitter 语法库：emacs-config/tree-sitter/libtree-sitter-verilog.so
;; ---------------------------------------------------------------------------
(when (require 'treesit nil t)
  (add-to-list 'treesit-extra-load-path
               (expand-file-name "tree-sitter" user-emacs-directory)))

;; ---------------------------------------------------------------------------
;; verilog-mode 全局设置
;; ---------------------------------------------------------------------------
(setq verilog-indent-level 2
      verilog-indent-level-module 2
      verilog-indent-level-declaration 2
      verilog-indent-level-behavioral 2
      verilog-indent-level-directive 1
      verilog-cexp-indent 2
      verilog-case-indent 2
      verilog-auto-newline nil
      verilog-auto-indent-on-newline t
      verilog-tab-always-indent t
      verilog-align-ifelse t
      verilog-auto-endcomments t
      verilog-auto-inst-param-value t
      verilog-auto-save-policy 'detect
      verilog-auto-lineup 'declarations
      verilog-library-flags '(".")
      verilog-typedef-regexp ".*_t$"
      ;; 供 M-x verilog-lint 使用（也可用 C-c f v）
      verilog-linter "verible-verilog-lint")

;; ---------------------------------------------------------------------------
;; 文件后缀 → 主模式
;; ---------------------------------------------------------------------------
(defcustom fpga-use-tree-sitter-mode nil
  "非 nil 时 .v/.sv 等后缀优先使用 tree-sitter 主模式。"
  :type 'boolean :group 'verilog-mode)

(let* ((ts (and fpga-use-tree-sitter-mode
                (require 'verilog-ts-mode nil t)
                (treesit-language-available-p 'verilog)))
       (verilog (if ts 'verilog-ts-mode 'verilog-mode)))
  (dolist (re '("\\.sv\\'" "\\.svh\\'" "\\.svi\\'"
                "\\.v\\'" "\\.vh\\'"
                "\\.vg\\'" "\\.vams\\'"))
    (setf (alist-get re auto-mode-alist nil nil #'string=) verilog)))

;; VHDL
(dolist (re '("\\.vhd\\'" "\\.vhdl\\'" "\\.vho\\'"))
  (setf (alist-get re auto-mode-alist nil nil #'string=) 'vhdl-mode))

;; XDC / SDC 约束文件、Vivado Tcl 脚本 → tcl-mode
(dolist (re '("\\.xdc\\'" "\\.sdc\\'" "\\.tcl\\'" "\\.do\\'" "\\.xpr.tcl\\'"))
  (setf (alist-get re auto-mode-alist nil nil #'string=) 'tcl-mode))

;; ---------------------------------------------------------------------------
;; 公共 hook：行号、补全、语法检查
;; ---------------------------------------------------------------------------
(defcustom fpga-flymake-verible-ruleset "none"
  "Flymake 后台检查使用的 verible 规则集。
\"none\" 只报语法错误——对历史遗留/自动生成的代码噪声最小；
\"default\" 报全部风格规则（行尾空格、命名风格等）。
想看风格问题时用 C-c f v 手动跑，或 C-c f s 临时切换。"
  :type '(choice (const "none") (const "default") string))

(defvar-local fpga-flymake-proc nil
  "当前缓冲区的 verible lint 进程。")

(defun fpga--parse-verible-lint (out-buf src-buf)
  "解析 OUT-BUF 中的 verible-verilog-lint 输出，返回诊断列表。"
  (with-current-buffer out-buf
    (goto-char (point-min))
    (let (diags)
      ;; verible 的行列格式是 “file:line:col-endcol: msg” 或
      ;; “file:line:col-endline:endcol: msg”，列号可能是一个区间。
      (while (re-search-forward
              "^\\([^:\n]+\\):\\([0-9]+\\):\\([0-9]+\\)\\(?:-[0-9]+\\(?::[0-9]+\\)?\\)?: \\(.*\\)$"
              nil t)
        (let* ((line (string-to-number (match-string 2)))
               (col  (string-to-number (match-string 3)))
               (msg  (string-trim (match-string 4)))
               (region (with-current-buffer src-buf
                         (ignore-errors (flymake-diag-region src-buf line col)))))
          (when region
            (push (flymake-make-diagnostic
                   src-buf (car region) (cdr region)
                   (if (string-match-p "\\`syntax\\|syntax error" msg) :error :warning)
                   msg)
                  diags))))
      diags)))

(defun fpga-verible-flymake (report-fn &rest _args)
  "Flymake 后端：调用 verible-verilog-lint 对当前缓冲区做实时检查。"
  (let ((src (buffer-file-name)))
    (cond
     ((not src)
      (funcall report-fn :panic :explanation "缓冲区无文件名"))
     ((not (executable-find "verible-verilog-lint"))
      (funcall report-fn :panic :explanation "找不到 verible-verilog-lint"))
     (t
      (when (process-live-p fpga-flymake-proc)
        (delete-process fpga-flymake-proc))
      (let* ((src-buf (current-buffer))
             (out-buf (generate-new-buffer " *verible-flymake*"))
             (proc (make-process
                    :name "verible-flymake"
                    :noquery t
                    :connection-type 'pipe
                    :buffer out-buf
                    :stderr out-buf
                    :command (list "verible-verilog-lint"
                                   (concat "--ruleset=" fpga-flymake-verible-ruleset)
                                   src))))
        (setq fpga-flymake-proc proc)
        (set-process-sentinel
         proc
         (lambda (p _ev)
           (unless (process-live-p p)
             (unwind-protect
                 (when (buffer-live-p src-buf)
                   (with-current-buffer src-buf
                     (funcall report-fn
                              (fpga--parse-verible-lint out-buf src-buf))))
               (when (buffer-live-p out-buf)
                 (kill-buffer out-buf)))))))))))

(defun fpga/hdl-hook ()
  "Verilog/VHDL 家族主模式的公共设置。
verilog-ext-mode / vhdl-ext-mode 都是 buffer-local 且要求当前主模式匹配，
因此必须在这里按主模式开启，不能全局启用。"
  (setq-local indent-tabs-mode nil)
  (subword-mode 1)
  (add-hook 'flymake-diagnostic-functions #'fpga-verible-flymake nil t)
  (flymake-mode 1)
  (when (fboundp 'corfu-mode) (corfu-mode 1))
  (cond
   ((derived-mode-p 'verilog-mode)
    (when (require 'verilog-ext nil t)
      (verilog-ext-mode 1)))
   ((derived-mode-p 'vhdl-mode)
    (when (require 'vhdl-ext nil t)
      (vhdl-ext-mode 1)))))

(dolist (hook '(verilog-mode-hook
                verilog-ts-mode-hook
                vhdl-mode-hook
                vhdl-ts-mode-hook))
  (add-hook hook #'fpga/hdl-hook))

;; ---------------------------------------------------------------------------
;; verilog-ext / vhdl-ext：在 fpga/hdl-hook 中按主模式启用（见上）
;; ---------------------------------------------------------------------------

;; ---------------------------------------------------------------------------
;; tree-sitter 主模式（可选）
;; ---------------------------------------------------------------------------
(with-eval-after-load 'verilog-ts-mode
  (setq verilog-ts-mode-indent-offset 2))

;; ---------------------------------------------------------------------------
;; VHDL
;; ---------------------------------------------------------------------------
(with-eval-after-load 'vhdl-mode
  (setq vhdl-beautify-options '(t t t t t t t t)))

;; ---------------------------------------------------------------------------
;; eglot + verible-verilog-ls（语言服务器，默认不自动启动）
;; ---------------------------------------------------------------------------
(when (require 'eglot nil t)
  (dolist (m '(verilog-mode verilog-ts-mode vhdl-mode vhdl-ts-mode))
    (add-to-list 'eglot-server-programs
                 (cons m '("verible-verilog-ls"))))
  (setq eglot-autoshutdown t
        eglot-events-buffer-size 0))

;; ---------------------------------------------------------------------------
;; apheleia：保存时用 verible-verilog-format 格式化
;; ---------------------------------------------------------------------------
(when (require 'apheleia nil t)
  (when (executable-find "verible-verilog-format")
    (add-to-list 'apheleia-formatters
                 '(verible-verilog-format "verible-verilog-format" "-"))
    (dolist (m '(verilog-mode verilog-ts-mode))
      (setf (alist-get m apheleia-mode-alist) 'verible-verilog-format))
    (apheleia-global-mode 1)))

;; ---------------------------------------------------------------------------
;; 按键：C-c h（HDL 相关）
;; ---------------------------------------------------------------------------
(defun fpga-verible-toggle-style ()
  "在\"仅语法\"与\"全部风格规则\"之间切换当前缓冲区的 Flymake 严格度。"
  (interactive)
  (setq-local fpga-flymake-verible-ruleset
              (if (equal fpga-flymake-verible-ruleset "none") "default" "none"))
  (flymake-start)
  (message "verible 规则集：%s" fpga-flymake-verible-ruleset))

(defvar fpga-hdl-map (make-sparse-keymap) "HDL 前缀键。")
(define-key fpga-hdl-map (kbd "e") #'eglot-ensure)
(define-key fpga-hdl-map (kbd "t")
            (lambda () (interactive)
              (if (fboundp 'verilog-ts-mode)
                  (verilog-ts-mode)
                (user-error "verilog-ts-mode 未安装"))))
(define-key fpga-hdl-map (kbd "a") #'verilog-auto)
(define-key fpga-hdl-map (kbd "A") #'verilog-delete-auto)
(define-key fpga-hdl-map (kbd "i") #'verilog-auto-inst)
(define-key fpga-hdl-map (kbd "d") #'verilog-diff-auto)
(define-key fpga-hdl-map (kbd "s") #'fpga-verible-toggle-style)
(global-set-key (kbd "C-c h") fpga-hdl-map)

(provide 'init-hdl)
;;; init-hdl.el ends here
