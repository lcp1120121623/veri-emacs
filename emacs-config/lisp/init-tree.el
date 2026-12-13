;;; init-tree.el --- treemacs 目录树侧边栏 -*- lexical-binding: t; -*-
;;
;; treemacs 提供常驻侧边栏文件树（MELPA 安装，见 init-packages.el）。
;; 内置 dired 仍然可用：C-x C-j 跳到当前文件所在目录，i 插入子目录，
;; $ 折叠，适合临时翻一翻；treemacs 适合在一个工程里长时间定位。
;;
;; 本模块做四件事：
;;   1. C-c d 前缀键位
;;   2. 启动 Emacs 后自动打开侧栏（`fpga-treemacs-start-on-boot' 可关掉，
;;      关掉后回到按需加载：第一次按 C-c d t 才加载 treemacs）
;;   3. 隐藏综合/仿真产物，避免目录树被 xsim.dir、*.jou、*.dcp 塞满
;;   4. 首次启动不再弹「Project root」，直接用当前工程/目录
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
;;; treemacs 加载后应用设置
;;; ---------------------------------------------------------------------------
;; 启动自动开树时会先 require treemacs；把 fpga-treemacs-start-on-boot 关掉后
;; 仍保持懒加载，首次按 C-c d t 才真正加载。
(defvar treemacs-width)
(defvar treemacs-width-is-initially-locked)
(defvar treemacs-display-in-side-window)
(defvar treemacs-ignored-file-predicates)
(declare-function treemacs-git-mode "treemacs-async" (&optional arg))

;; 启动自动显示侧栏要用的 treemacs API（require 之后才可用）。
(declare-function treemacs-current-visibility "treemacs-core-utils" ())
(declare-function treemacs-current-workspace "treemacs-workspaces" ())
(declare-function treemacs-workspace->projects "treemacs-workspaces" (workspace))
(declare-function treemacs-do-add-project-to-workspace "treemacs-interface" (path name))
(declare-function treemacs-start-on-boot "treemacs" (&optional focus-treemacs))
(declare-function project-root "project" (project))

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

;;; ---------------------------------------------------------------------------
;;; 启动时打开侧栏
;;; ---------------------------------------------------------------------------
(defgroup fpga-treemacs nil
  "treemacs 目录树。"
  :group 'tools)

(defcustom fpga-treemacs-start-on-boot t
  "非 nil 时，启动 Emacs 后自动显示 treemacs 侧边栏。
设为 nil 则恢复按需加载：第一次按 C-c d t 才加载 treemacs。
守护进程（--daemon）下不会在守护进程启动时显示，改为每个客户端 frame 建好后显示。"
  :type 'boolean)

(defun fpga-treemacs--boot-root ()
  "启动时 treemacs 使用的根目录。
优先取当前文件（没有文件时取 `default-directory'）所属工程的根；
找不出版本控制/工程标记时，退回该目录本身。"
  (let* ((file (buffer-file-name))
         (dir (file-name-as-directory
               (or (and file (file-name-directory file))
                   default-directory)))
         (project (and (file-directory-p dir)
                       (ignore-errors (project-current nil dir)))))
    (or (and project (project-root project))
        (and (file-directory-p dir) dir))))

(defun fpga-treemacs--boot ()
  "显示 treemacs 侧栏，焦点仍留在原来的窗口。
工作区为空时直接把当前工程/目录加进来，避免启动时弹「Project root」询问。
侧栏已经可见时什么都不做（重复调用是安全的，不会把它关掉）。"
  (require 'treemacs)
  (unless (eq (treemacs-current-visibility) 'visible)
    (let ((root (fpga-treemacs--boot-root)))
      (when (and root
                 (null (treemacs-workspace->projects (treemacs-current-workspace))))
        (treemacs-do-add-project-to-workspace
         root (file-name-nondirectory (directory-file-name root)))))
    (treemacs-start-on-boot)))

(defun fpga-treemacs--boot-maybe (&rest _)
  "启动钩子：按 `fpga-treemacs-start-on-boot' 决定是否显示侧栏。
batch 模式跳过；出错只报一条消息，不能让侧栏问题拖垮启动。"
  (when (and fpga-treemacs-start-on-boot
             (not noninteractive))
    (condition-case err
        (fpga-treemacs--boot)
      (error (message "treemacs 启动侧栏失败：%s" (error-message-string err))))))

;; 普通启动走 emacs-startup-hook（此时命令行给的文件已经打开，能取到工程根）；
;; 守护进程启动时还没有 frame，改在客户端 frame 建好后显示。
(if (daemonp)
    (add-hook 'server-after-make-frame-hook #'fpga-treemacs--boot-maybe)
  (add-hook 'emacs-startup-hook #'fpga-treemacs--boot-maybe))

(provide 'init-tree)
;;; init-tree.el ends here
