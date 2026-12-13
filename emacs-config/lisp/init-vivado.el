;;; init-vivado.el --- Xilinx Vivado / xsim 集成 -*- lexical-binding: t; -*-
;;
;; 提供：
;;   读入 + 综合 / 实现 / 生成比特流（batch 模式，结果进 compilation 缓冲，
;;   M-x next-error 可跳到出错的文件行）
;;   运行任意 Tcl 脚本、打开工程 GUI、xvlog/xelab/xsim 仿真 + GTKWave
;;
;; 默认使用 /tools/Xilinx/Vivado/2022.1；可用 M-x customize-group RET fpga-vivado
;; 切换到 /opt/Xilinx/2026.1 或 PATH 中的 ~/bin/vivado（Docker 版 2018.3）。
;;
;;; Code:

(require 'compile)

(defgroup fpga-vivado nil
  "Xilinx Vivado 集成。"
  :group 'tools
  :prefix "vivado-")

(defcustom vivado-executable
  (or (and (file-executable-p "/tools/Xilinx/Vivado/2022.1/bin/vivado")
           "/tools/Xilinx/Vivado/2022.1/bin/vivado")
      (and (file-executable-p "/opt/Xilinx/2026.1/Vivado/bin/vivado")
           "/opt/Xilinx/2026.1/Vivado/bin/vivado")
      (executable-find "vivado")
      "vivado")
  "vivado 可执行文件路径。"
  :type 'file)

(defcustom vivado-default-part "xc7z020clg484-1"
  "综合/实现默认器件型号（可在每条命令执行时修改）。"
  :type 'string)

(defcustom vivado-default-top nil
  "默认顶层模块名；nil 表示用文件名（去掉扩展名）。"
  :type '(choice (const :tag "按文件名推断" nil) string))

(defcustom vivado-extra-tcl nil
  "追加到自动生成 Tcl 脚本末尾的字符串（例如自定义 report 或约束）。"
  :type '(choice (const :tag "无" nil) string))

;; ---------------------------------------------------------------------------
;; 环境（settings64.sh）与命令拼装
;; ---------------------------------------------------------------------------
(defun vivado--guess-settings (exe)
  "推断 EXE 对应的 settings64.sh。"
  (let ((s (expand-file-name "../settings64.sh" (file-name-directory exe))))
    (and (file-exists-p s) s)))

(defun vivado--settings ()
  "返回当前生效的 settings64.sh（没有则 nil）。"
  (or (and (boundp 'vivado-settings-script) vivado-settings-script)
      (vivado--guess-settings vivado-executable)))

(defvar vivado-settings-script nil
  "Vivado settings64.sh 路径；nil 表示自动推断。")

(defun vivado--shell (command)
  "把 COMMAND 包装成已 source Vivado 环境的 bash 命令。"
  (let ((settings (vivado--settings)))
    (if (and settings (file-exists-p settings))
        (format "bash -lc %s"
                (shell-quote-argument
                 (concat "source " (shell-quote-argument settings)
                         " >/dev/null 2>&1; " command)))
      command)))

(defun vivado--compilation (name command)
  "在名为 NAME 的 compilation 缓冲中执行 COMMAND。"
  (compilation-start (vivado--shell command) 'compilation-mode
                     (lambda (_) (concat "*" name "*"))))

;; Vivado / xsim 的错误格式：ERROR: [Synth 8-439] ... [/path/file.v:12]
(add-to-list 'compilation-error-regexp-alist-alist
             '(vivado
               "^\\(?:ERROR\\|CRITICAL WARNING\\): \\[[^]]*\\][^[]*\\[\\([^][:]+\\):\\([0-9]+\\)\\]"
               1 2))
(add-to-list 'compilation-error-regexp-alist 'vivado)

;; ---------------------------------------------------------------------------
;; 工具函数
;; ---------------------------------------------------------------------------
(defun vivado--hdl-file ()
  "当前缓冲区对应的 HDL 文件；不是则询问。"
  (let ((f (buffer-file-name)))
    (if (and f (string-match-p "\\.\\(sv\\|svh\\|v\\|vh\\)\\'" f))
        f
      (read-file-name "HDL 源文件: " nil nil t nil
                      (lambda (n) (string-match-p "\\.\\(sv\\|svh\\|v\\|vh\\)\\'" n))))))

(defun vivado--ask-top (file)
  "询问顶层模块名，默认取 FILE 文件名（批处理/脚本中不询问）。"
  (let ((default (file-name-nondirectory (file-name-sans-extension file))))
    (or vivado-default-top
        (if noninteractive
            default
          (read-string "顶层模块: " default)))))

(defun vivado--ask-part ()
  "询问器件型号（批处理/脚本中直接返回 vivado-default-part）。"
  (if noninteractive
      vivado-default-part
    (read-string "器件型号 (part): " vivado-default-part)))

(defun vivado--tcl (file top part stages)
  "生成批处理 Tcl。STAGES 可为 \\='rtl \\='synth \\='impl \\='bitstream。"
  (concat
   (format "read_verilog -sv {%s}\n" file)
   (if (eq stages 'rtl)
       (format "synth_design -rtl -name rtl_1 -top %s -part %s\n" top part)
     (format "synth_design -top %s -part %s\n" top part))
   (when (memq stages '(impl bitstream))
     (concat "opt_design\n"
             "place_design\n"
             "route_design\n"
             "write_checkpoint -force post_route.dcp\n"
             "report_route_status -file route_status.rpt\n"))
   (when (eq stages 'bitstream)
     "write_bitstream -force -no_partial_bitfile\n")
   (when (memq stages '(synth impl bitstream))
     (concat "report_utilization -file util.rpt\n"
             "report_timing_summary -file timing.rpt\n"))
   (when vivado-extra-tcl (concat vivado-extra-tcl "\n"))))

(defun vivado--run-tcl (tcl name)
  "把 TCL 写入临时文件并以 batch 模式执行。"
  (let* ((tmp (make-temp-file "vivado-" nil ".tcl")))
    (with-temp-file tmp (insert tcl))
    (vivado--compilation
     name
     (concat (shell-quote-argument vivado-executable)
             " -mode batch -nojournal -nolog -notrace -source "
             (shell-quote-argument tmp)))))

(defun vivado--flow (label stages)
  "对当前文件执行 LABEL 流程。"
  (let* ((file (vivado--hdl-file))
         (top (vivado--ask-top file))
         (part (vivado--ask-part))
         (default-directory (file-name-directory file)))
    (vivado--run-tcl (vivado--tcl file top part stages)
                     (format "vivado-%s:%s" label (file-name-nondirectory file)))))

;; ---------------------------------------------------------------------------
;; 交互命令
;; ---------------------------------------------------------------------------
(defun vivado-elaborate ()
  "只做读入与 RTL 展开（synth_design -rtl），用于快速排查语法/端口问题。"
  (interactive)
  (vivado--flow "elaborate" 'rtl))

(defun vivado-synth ()
  "综合当前 HDL 文件，输出 util.rpt / timing.rpt / post_route.dcp 前的 checkpoint。"
  (interactive)
  (vivado--flow "synth" 'synth))

(defun vivado-impl ()
  "综合 + opt/place/route，输出 post_route.dcp 与时序/资源报告。"
  (interactive)
  (vivado--flow "impl" 'impl))

(defun vivado-bitstream ()
  "综合 + 实现 + 生成 .bit 比特流。"
  (interactive)
  (vivado--flow "bitstream" 'bitstream))

(defun vivado-run-tcl-file (file)
  "用 Vivado batch 模式执行 Tcl 脚本 FILE。"
  (interactive
   (list (or (and (buffer-file-name)
                  (string-match-p "\\.tcl\\'" (buffer-file-name))
                  (buffer-file-name))
             (read-file-name "Tcl 脚本: " nil nil t nil
                             (lambda (n) (string-match-p "\\.tcl\\'" n))))))
  (let ((default-directory (file-name-directory file)))
    (vivado--compilation
     (format "vivado-tcl:%s" (file-name-nondirectory file))
     (concat (shell-quote-argument vivado-executable)
             " -mode batch -nojournal -nolog -notrace -source "
             (shell-quote-argument file)))))

(defun vivado-run-tcl-region (beg end)
  "把选中区域的 Tcl 交给 Vivado batch 执行。"
  (interactive "r")
  (vivado--run-tcl (buffer-substring-no-properties beg end) "vivado-region"))

(defun vivado-open-gui ()
  "启动 Vivado 图形界面。"
  (interactive)
  (let ((proc (start-process "vivado-gui" nil "bash" "-lc"
                             (concat "source "
                                     (shell-quote-argument (or (vivado--settings) "/dev/null"))
                                     " >/dev/null 2>&1; exec "
                                     (shell-quote-argument vivado-executable)
                                     " -mode gui"))))
    (set-process-query-on-exit-flag proc nil)
    (message "已启动 Vivado GUI（DISPLAY=%s）" (or (getenv "DISPLAY") "无"))))

(defun vivado-open-project (xpr)
  "用 Vivado GUI 打开工程文件 XPR。"
  (interactive
   (list (read-file-name "Vivado 工程: " nil nil t nil
                         (lambda (n) (string-match-p "\\.xpr\\'" n)))))
  (let ((proc (start-process "vivado-project" nil "bash" "-lc"
                             (concat "source "
                                     (shell-quote-argument (or (vivado--settings) "/dev/null"))
                                     " >/dev/null 2>&1; exec "
                                     (shell-quote-argument vivado-executable) " "
                                     (shell-quote-argument xpr)))))
    (set-process-query-on-exit-flag proc nil)
    (message "正在打开工程：%s" (file-name-nondirectory xpr))))

(defun vivado-xsim-run (file top)
  "用 xvlog/xelab/xsim 编译并仿真 FILE，顶层为 TOP。"
  (interactive
   (let ((f (vivado--hdl-file)))
     (list f (vivado--ask-top f))))
  (let* ((default-directory (file-name-directory file))
         (snap "xsim_snap"))
    (vivado--compilation
     (format "xsim:%s" (file-name-nondirectory file))
     (concat "xvlog -sv " (shell-quote-argument file)
             " && xelab -debug typical " top " -s " snap
             " && xsim " snap " -R")))
  (message "仿真结束后可用 C-c f w 打开 GTKWave（需 testbench 里写 $dumpfile/$dumpvars）"))

;; ---------------------------------------------------------------------------
;; 按键：C-c v
;; ---------------------------------------------------------------------------
(defvar fpga-vivado-map (make-sparse-keymap) "Vivado 前缀键。")
(define-key fpga-vivado-map (kbd "e") #'vivado-elaborate)
(define-key fpga-vivado-map (kbd "s") #'vivado-synth)
(define-key fpga-vivado-map (kbd "i") #'vivado-impl)
(define-key fpga-vivado-map (kbd "b") #'vivado-bitstream)
(define-key fpga-vivado-map (kbd "t") #'vivado-run-tcl-file)
(define-key fpga-vivado-map (kbd "r") #'vivado-run-tcl-region)
(define-key fpga-vivado-map (kbd "x") #'vivado-xsim-run)
(define-key fpga-vivado-map (kbd "p") #'vivado-open-project)
(define-key fpga-vivado-map (kbd "g") #'vivado-open-gui)
(global-set-key (kbd "C-c v") fpga-vivado-map)

(provide 'init-vivado)
;;; init-vivado.el ends here
