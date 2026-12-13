;;; init-tree.el --- treemacs 目录树侧边栏 -*- lexical-binding: t; -*-
;;
;; treemacs 提供常驻侧边栏文件树（MELPA 安装，见 init-packages.el）。
;; 内置 dired 仍然可用：C-x C-j 跳到当前文件所在目录，i 插入子目录，
;; $ 折叠，适合临时翻一翻；treemacs 适合在一个工程里长时间定位。
;;
;; 本模块做三件事：
;;   1. C-c d 前缀键位
;;   2. 首次打开侧栏时才加载 treemacs（不拖慢启动）
;;   3. 隐藏综合/仿真产物，避免目录树被 xsim.dir、*.jou、*.dcp 塞满
;;
;;; Code:

;;; ---------------------------------------------------------------------------
;;; 键位
;;; ---------------------------------------------------------------------------
(defvar fpga-tree-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "t") #'treemacs)
    (define-key map (kbd "f") #'treemacs-find-file)
    (define-key map (kbd "p") #'treemacs-add-and-display-current-project)
    (define-key map (kbd "s") #'treemacs-select-window)
    (define-key map (kbd "o") #'treemacs-select-directory)
    map)
  "C-c d 前缀键位表：treemacs 目录树。")

(global-set-key (kbd "C-c d") fpga-tree-map)

;;; ---------------------------------------------------------------------------
;;; 忽略 FPGA 工程产物
;;; ---------------------------------------------------------------------------
(defun fpga-treemacs-ignore-artifact-p (name _path)
  "在 treemacs 里隐藏综合/仿真产物。
NAME 是文件名或目录名，_PATH 是绝对路径（treemacs 谓词签名要求两个参数）。
只过滤明显是工具生成的东西，源码、约束、脚本一律保留。"
  (and (string-match-p
        (rx (or (seq bos "." (or "Xil" "cache"))              ; .Xil/ .cache/
                (seq bos (or "xsim.dir" "vivado_"))           ; 仿真/综合工作目录
                (seq "." (or "jou" "log" "pb" "str" "dcp"
                             "wdb" "backup") eos)))           ; 日志与中间文件
        name)
       t))

;;; ---------------------------------------------------------------------------
;;; 打开侧栏时才应用设置
;;; ---------------------------------------------------------------------------
;; treemacs 是 autoload 的：这里只声明变量，首次按 C-c d t 才真正加载。
(defvar treemacs-width)
(defvar treemacs-width-is-initially-locked)
(defvar treemacs-display-in-side-window)
(defvar treemacs-ignored-file-predicates)
(declare-function treemacs-git-mode "treemacs-async" (&optional arg))

(with-eval-after-load 'treemacs
  (setq treemacs-width 30
        treemacs-width-is-initially-locked nil
        treemacs-display-in-side-window t)

  (add-to-list 'treemacs-ignored-file-predicates
               #'fpga-treemacs-ignore-artifact-p)

  ;; git 状态着色：deferred 版先渲染再上色，大工程打开更快；非 git 目录静默跳过。
  (when (fboundp 'treemacs-git-mode)
    (condition-case err
        (treemacs-git-mode 'deferred)
      (error (message "treemacs-git-mode 未启用：%s" (error-message-string err))))))

(provide 'init-tree)
;;; init-tree.el ends here
