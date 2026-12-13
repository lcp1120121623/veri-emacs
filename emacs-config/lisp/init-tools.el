;;; init-tools.el --- 外部 HDL 工具封装 -*- lexical-binding: t; -*-
;;
;; 封装系统中已有的：verible（本仓库 tools/verible）、verilator、iverilog、
;; gtkwave、ctags。统一挂在 C-c f 前缀下，结果写入 compilation 缓冲，
;; 可直接 M-x next-error 跳到出错行。
;;
;;; Code:

(require 'compile)                       ; 需要 compilation-error-regexp-alist-alist

;; ---------------------------------------------------------------------------
;; 根目录与 PATH
;; ---------------------------------------------------------------------------
(defvar fpga/root
  (file-name-directory (directory-file-name user-emacs-directory))
  "veri-emacs 工作区根目录。")

(defvar fpga/verible-dir (expand-file-name "tools/verible/bin" fpga/root))

(when (file-directory-p fpga/verible-dir)
  (add-to-list 'exec-path fpga/verible-dir)
  (setenv "PATH" (concat fpga/verible-dir ":" (getenv "PATH"))))

;; ---------------------------------------------------------------------------
;; verilator / verilator 报错解析（compile 模式可点击）
;; ---------------------------------------------------------------------------
(add-to-list 'compilation-error-regexp-alist-alist
             '(fpga-verilator
               "^%Error\\(?:-[A-Za-z0-9_]*\\)?: \\([^:\n]+\\):\\([0-9]+\\):\\([0-9]+\\):"
               1 2 3))
(add-to-list 'compilation-error-regexp-alist 'fpga-verilator)

(add-to-list 'compilation-error-regexp-alist-alist
             '(fpga-verible
               "^\\([^ \n][^:\n]+\\):\\([0-9]+\\):\\([0-9]+\\)\\(?:-[0-9]+\\(?::[0-9]+\\)?\\)?: \\(.*\\)$"
               1 2 3))
(add-to-list 'compilation-error-regexp-alist 'fpga-verible)

(defun fpga--file ()
  "返回当前缓冲区的文件名，不存在则报错。"
  (or (buffer-file-name) (user-error "当前缓冲区没有关联文件")))

(defun fpga--run (name command)
  "在 compilation 缓冲区 NAME 中执行 COMMAND。"
  (let ((default-directory (file-name-directory (fpga--file))))
    (compilation-start command 'compilation-mode
                       (lambda (_) (concat "*" name "*")))))

;;;###autoload
(defun fpga-verilator-lint ()
  "用 verilator 对当前文件做 lint（含 --timing、-Wall）。"
  (interactive)
  (fpga--run "verilator-lint"
             (format "verilator --lint-only -Wall --timing -sv %s"
                     (shell-quote-argument (fpga--file)))))

;;;###autoload
(defun fpga-iverilog-compile ()
  "用 iverilog 编译当前文件，检查语法错误。"
  (interactive)
  (fpga--run "iverilog"
             (format "iverilog -g2012 -o /tmp/iv_out.vvp %s"
                     (shell-quote-argument (fpga--file)))))

;;;###autoload
(defun fpga-verible-lint ()
  "用 verible-verilog-lint 检查当前文件（语法 + 风格规则）。"
  (interactive)
  (fpga--run "verible-lint"
             (format "verible-verilog-lint --ruleset=default %s"
                     (shell-quote-argument (fpga--file)))))

;;;###autoload
(defun fpga-verible-format-buffer ()
  "用 verible-verilog-format 格式化当前缓冲区。"
  (interactive)
  (unless (executable-find "verible-verilog-format")
    (user-error "找不到 verible-verilog-format"))
  (let ((err (call-process-region (point-min) (point-max)
                                  "verible-verilog-format" t t nil "-")))
    (unless (and (numberp err) (zerop err))
      (user-error "verible-verilog-format 失败（退出码 %s）" err))))

;;;###autoload
(defun fpga-verible-syntax-tree ()
  "显示当前文件的 tree-sitter 语法树（verible 版，便于调试）。"
  (interactive)
  (fpga--run "verible-syntax"
             (format "verible-verilog-syntax --printtree %s"
                     (shell-quote-argument (fpga--file)))))

;;;###autoload
(defun fpga-gtkwave (file)
  "用 GTKWave 打开波形 FILE（默认取当前目录最近的 .vcd）。"
  (interactive
   (list (or (and (buffer-file-name)
                  (let ((vcd (concat (file-name-sans-extension
                                      (buffer-file-name))
                                     ".vcd")))
                    (and (file-exists-p vcd) vcd)))
             (read-file-name "波形文件: " nil nil t nil
                             (lambda (f) (string-match-p "\\.\\(vcd\\|fst\\|ghw\\)\\'" f))))))
  (unless (file-exists-p file) (user-error "文件不存在：%s" file))
  (start-process "gtkwave" nil "gtkwave" file)
  (message "GTKWave: %s" file))

;;;###autoload
(defun fpga-ctags-generate ()
  "为当前项目生成 TAGS（universal-ctags）。"
  (interactive)
  (let ((root (locate-dominating-file default-directory ".git")))
    (fpga--run "ctags"
               (format "ctags -e -R --languages=verilog,systemverilog,vhdl %s"
                       (shell-quote-argument (or root default-directory))))))

;;;###autoload
(defun fpga-copy-file-path (&optional dir)
  "复制当前文件的绝对路径；带前缀参数 DIR 时复制所在目录。
路径同时进 kill ring，C-y 即可粘到 Vivado Tcl Console 或终端。"
  (interactive "P")
  (let ((path (fpga--file)))
    (kill-new (if dir (file-name-directory path) path))
    (message "已复制：%s" (car kill-ring))))

;; ---------------------------------------------------------------------------
;; 按键：C-c f
;; ---------------------------------------------------------------------------
(defvar fpga-tools-map (make-sparse-keymap) "FPGA 工具前缀键。")
(define-key fpga-tools-map (kbd "l") #'fpga-verilator-lint)
(define-key fpga-tools-map (kbd "i") #'fpga-iverilog-compile)
(define-key fpga-tools-map (kbd "v") #'fpga-verible-lint)
(define-key fpga-tools-map (kbd "f") #'fpga-verible-format-buffer)
(define-key fpga-tools-map (kbd "t") #'fpga-verible-syntax-tree)
(define-key fpga-tools-map (kbd "w") #'fpga-gtkwave)
(define-key fpga-tools-map (kbd "g") #'fpga-ctags-generate)
(define-key fpga-tools-map (kbd "p") #'fpga-copy-file-path)
(global-set-key (kbd "C-c f") fpga-tools-map)

(provide 'init-tools)
;;; init-tools.el ends here
