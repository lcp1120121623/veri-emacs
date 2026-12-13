;;; init-dsh.el --- 在 Emacs 里接入 DeepSeek Harness -*- lexical-binding: t; -*-
;;
;; 两种接法：
;;
;; 1) dsh-shell —— 真正的“agent shell”（本文件主功能）
;;    在每个 `» ` 提示后输入任务，回车执行。底层调用
;;        dsh headless --json [-—session-id ID] -
;;    任务经 stdin 传入，stdout 的 NDJSON 事件流被解析：
;;        {"type":"session","sessionId":...}   记录会话 id
;;        {"type":"thinking","text":...}       推理（灰色）
;;        {"type":"text","text":...}           回答正文
;;        {"type":"final","text":...}          本轮结束（不重复插入正文）
;;        {"type":"error",...}                 错误（红色）
;;    第 2 轮起自动带 --session-id，等于在同一个会话里连续追问。
;;
;; 2) dsh-tui —— 把 dsh 自带的全屏 TUI 放进终端缓冲区（ansi-term）
;;    功能最全（工具调用、审批等都有界面），但需要真终端。
;;
;; 依赖：`dsh` 在 PATH 上；headless profile 首次运行会自动创建。
;;
;;; Code:

(defgroup dsh nil
  "DeepSeek Harness 集成。"
  :group 'tools
  :prefix "dsh-")

(defcustom dsh-executable "dsh"
  "dsh 可执行文件。"
  :type 'string)

(defcustom dsh-tui-executable "dsh-tui"
  "dsh TUI 可执行文件（全屏界面）。"
  :type 'string)

(defcustom dsh-tui-backend 'eat
  "跑 dsh TUI 用的终端后端。
eat    —— 纯 Elisp，CJK 宽字符/真彩色/重绘处理最好（推荐）；
vterm  —— libvterm 原生，最接近 GNOME Terminal（需 libvterm-dev + 编译）；
term   —— Emacs 自带 ansi-term，宽字符与复杂转义支持较弱（排版容易错位）。"
  :type '(choice (const :tag "eat" eat)
                 (const :tag "vterm" vterm)
                 (const :tag "ansi-term" term)))

(defcustom dsh-profile "headless"
  "dsh --profile 使用的档案。"
  :type 'string)

(defcustom dsh-extra-args nil
  "追加到 headless 调用的参数，例如 (\"--permission-mode\" \"workspace-write\")。"
  :type '(repeat string))

(defcustom dsh-show-reasoning t
  "是否在 *dsh* 缓冲里显示模型的推理内容（灰色）。"
  :type 'boolean)

(defcustom dsh-strip-socks-proxy t
  "非 nil 时启动 dsh 前从子进程环境里去掉 ALL_PROXY/all_proxy。
Node 的 undici 不支持 SOCKS 代理，留着只会让 dsh 每轮打印一条警告；
HTTP(S)_PROXY 仍然生效，走正常代理。"
  :type 'boolean)

(defcustom dsh-default-directory nil
  "dsh 的工作目录；nil 表示继承当前 buffer 的 `default-directory'。
决定 agent 能看到的文件范围与 .env 查找位置。"
  :type '(choice (const :tag "当前 buffer" nil) directory))

;; ---------------------------------------------------------------------------
;; 状态
;; ---------------------------------------------------------------------------
(defvar-local dsh--session nil "本缓冲已建立的会话 id。")
(defvar-local dsh--proc nil "正在运行的 headless 进程。")
(defvar-local dsh--input-start nil "输入区起点（marker，提示符之后）。")
(defvar-local dsh--prompt-start nil "提示符起点（marker，用于改写用户回合）。")
(defvar-local dsh--partial "" "NDJSON 半行缓冲。")

(defface dsh-prompt-face '((t :inherit font-lock-keyword-face :weight bold))
  "dsh 输入提示符。")
(defface dsh-reasoning-face '((t :inherit shadow :slant italic))
  "dsh 推理内容。")
(defface dsh-error-face '((t :inherit error))
  "dsh 错误。")
(defface dsh-session-face '((t :inherit success :height 0.9))
  "会话 id 提示。")

;; ---------------------------------------------------------------------------
;; 事件处理
;; ---------------------------------------------------------------------------
(defun dsh--insert (text &optional face)
  "在缓冲末尾插入 TEXT（可选 FACE），保持输入区在最后。"
  (save-excursion
    (goto-char (point-max))
    (let ((inhibit-read-only nil)
          (start (point)))
      (insert text)
      (when face (put-text-property start (point) 'face face)))))

(defun dsh--handle-event (ev)
  "处理单条 NDJSON 事件 EV（alist）。"
  (let ((type (alist-get 'type ev)))
    (pcase type
      ("session"
       (let ((new (alist-get 'sessionId ev)))
         (unless (equal new dsh--session)
           (setq dsh--session new)
           (when new
             (dsh--insert (format "\n[session %s]\n" new) 'dsh-session-face)))))
      ("thinking"
       (when dsh-show-reasoning
         (let ((text (alist-get 'text ev)))
           (when (and text (> (length text) 0))
             (dsh--insert (concat text "\n") 'dsh-reasoning-face)))))
      ("text"
       (let ((text (alist-get 'text ev)))
         (when (and text (> (length text) 0))
           (dsh--insert (concat text "\n")))))
      ("status"
       (let ((msg (or (alist-get 'message ev) (alist-get 'status ev))))
         (when msg (dsh--insert (format "\n[%s]\n" msg) 'shadow))))
      ("error"
       (dsh--insert (format "\n[error] %s\n"
                            (or (alist-get 'message ev) (alist-get 'code ev) "unknown"))
                    'dsh-error-face))
      ("final"
       ;; 正文已由 text 事件流出，这里只收尾，避免重复。
       nil)
      (_ nil))))

(defun dsh--filter (proc chunk)
  "解析 PROC 的 CHUNK（可能含多行/半行 NDJSON）。"
  (let ((buf (process-buffer proc)))
    (when (buffer-live-p buf)
      (with-current-buffer buf
        (let* ((text (concat dsh--partial chunk))
               (lines (split-string text "\n")))
          (setq dsh--partial (car (last lines)))
          (dolist (line (butlast lines))
            (unless (string-empty-p (string-trim line))
              (condition-case nil
                  (let ((ev (json-parse-string line :object-type 'alist
                                                    :array-type 'list
                                                    :null-object nil
                                                    :false-object nil)))
                    (when (listp ev) (dsh--handle-event ev)))
                (error (dsh--insert (concat line "\n")))))))))))

(defun dsh--sentinel (proc _event)
  "PROC 结束时补一个提示符。"
  (when (memq (process-status proc) '(exit signal))
    (let ((buf (process-buffer proc)))
      (when (buffer-live-p buf)
        (with-current-buffer buf
          (setq dsh--proc nil)
          (let ((code (process-exit-status proc)))
            (when (and (numberp code) (/= code 0))
              (dsh--insert (format "[exit %s]\n" code) 'dsh-error-face)))
          (dsh--prompt))))))

(defun dsh--prompt ()
  "在缓冲末尾放置输入提示符，并把 `dsh--input-start' 指到提示符之后。"
  (let ((inhibit-read-only nil))
    (save-excursion
      (goto-char (point-max))
      (insert "\n")
      (setq dsh--prompt-start (point-marker))
      (insert (propertize "» " 'face 'dsh-prompt-face
                          'rear-nonsticky t 'field 'dsh-input))
      (setq dsh--input-start (point-marker)))))

;; ---------------------------------------------------------------------------
;; 发送
;; ---------------------------------------------------------------------------
(defun dsh-send-input ()
  "把 `» ` 之后的文本作为任务发给 dsh。"
  (interactive)
  (when (and dsh--proc (process-live-p dsh--proc))
    (user-error "上一轮还在运行，等它结束或 C-c C-k 中止"))
  (let* ((start (or dsh--input-start (point-min)))
         (text (string-trim (buffer-substring-no-properties start (point-max)))))
    (if (string-empty-p text)
        (message "空任务")
      (let ((inhibit-read-only nil))
        ;; 连提示符一起删掉，改写成一条用户回合
        (delete-region (or dsh--prompt-start (max (point-min) (1- start)))
                       (point-max))
        (insert (propertize "» " 'face 'dsh-prompt-face) text "\n"))
      (setq dsh--input-start nil)
      (dsh--run-task text))))

(defun dsh--clean-environment ()
  "去掉 ALL_PROXY/all_proxy 的进程环境副本（Node 不支持 SOCKS）。"
  (if dsh-strip-socks-proxy
      (let ((case-fold-search t))
        (seq-remove (lambda (entry)
                      (string-match-p "\\`all_proxy=" entry))
                    process-environment))
    process-environment))

(defun dsh--run-task (prompt)
  "启动一次 headless 任务 PROMPT。"
  (let* ((dir (or dsh-default-directory default-directory))
         (default-directory dir)
         (process-environment (dsh--clean-environment))
         (args (append (list dsh-executable
                             "--profile" dsh-profile
                             "--json")
                       (when dsh--session (list "--session-id" dsh--session))
                       dsh-extra-args
                       (list "-")))
         (proc (make-process
                :name "dsh-headless"
                :buffer (current-buffer)
                :command args
                :coding 'utf-8-unix
                :connection-type 'pipe
                :noquery t
                :filter #'dsh--filter
                :sentinel #'dsh--sentinel)))
    (setq dsh--proc proc
          dsh--partial "")
    (process-send-string proc (concat prompt "\n"))
    (process-send-eof proc)))

(defun dsh-interrupt ()
  "中止当前任务。"
  (interactive)
  (if (and dsh--proc (process-live-p dsh--proc))
      (progn (delete-process dsh--proc)
             (setq dsh--proc nil)
             (dsh--insert "\n[interrupted]\n" 'dsh-error-face)
             (dsh--prompt))
    (message "没有正在运行的任务")))

;; ---------------------------------------------------------------------------
;; 入口
;; ---------------------------------------------------------------------------
(defvar dsh-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "RET") #'dsh-send-input)
    (define-key map (kbd "C-c C-k") #'dsh-interrupt)
    (define-key map (kbd "C-c C-n") #'dsh-new-session)
    map))

(define-derived-mode dsh-mode fundamental-mode "DSH"
  "DeepSeek Harness 交互缓冲。"
  (setq-local dsh--input-start nil)
  (setq-local dsh--session nil)
  (setq-local dsh--proc nil)
  (setq-local truncate-lines nil))

(defun dsh-new-session ()
  "清空当前缓冲的会话，下一轮开新会话。"
  (interactive)
  (setq dsh--session nil)
  (message "下一轮将开启新会话"))

(defun dsh-shell (&optional directory)
  "打开 *dsh* agent shell。DIRECTORY 作为 agent 的工作目录。"
  (interactive "DDirectory: ")
  (let ((buf (get-buffer-create "*dsh*")))
    (with-current-buffer buf
      (unless (derived-mode-p 'dsh-mode) (dsh-mode))
      (setq default-directory (or directory dsh-default-directory default-directory))
      (when (= (point-max) (point-min))
        (dsh--insert (format "DeepSeek Harness · profile=%s · cwd=%s\n"
                             dsh-profile default-directory)
                     'shadow))
      (goto-char (point-max))
      (unless dsh--input-start (dsh--prompt)))
    (pop-to-buffer buf)
    (goto-char (point-max))))

(defun dsh-ask (prompt)
  "一次性提问 PROMPT（沿用 *dsh* 的会话）。"
  (interactive "sDSH 任务: ")
  (dsh-shell)
  (with-current-buffer "*dsh*"
    (dsh--run-task prompt)))

(defun dsh-ask-region (beg end)
  "把选中区域作为上下文，问 dsh 解释/审查它。"
  (interactive "r")
  (let ((code (buffer-substring-no-properties beg end))
        (file (buffer-file-name)))
    (dsh-ask (format "请解释下面这段代码的功能与潜在问题（文件：%s）：\n\n```\n%s\n```"
                     (or file "scratch") code))))

;; ---------------------------------------------------------------------------
;; TUI：把 dsh 自带界面放进终端缓冲
;; ---------------------------------------------------------------------------
(defun dsh-tui (&optional resume directory)
  "运行 dsh TUI（后端由 `dsh-tui-backend' 决定）。
前缀参数 RESUME 时续接上次会话；DIRECTORY 为工作目录（默认继承当前 buffer）。"
  (interactive (list current-prefix-arg))
  (let ((default-directory (or directory dsh-default-directory default-directory))
        (program (concat dsh-tui-executable (if resume " --resume" ""))))
    (message "启动 %s（backend=%s, cwd=%s）"
             program dsh-tui-backend default-directory)
    (pcase dsh-tui-backend
      ('eat (if (fboundp 'eat)
                (eat program)
              (ansi-term program "*dsh-tui*")))
      ('vterm (if (fboundp 'vterm)
                  (vterm program)
                (user-error "vterm 未安装：sudo apt install libvterm-dev cmake，再 M-x package-install RET vterm")))
      (_ (ansi-term program "*dsh-tui*")))))

(defun dsh-tui-project ()
  "在当前工程根目录启动 dsh TUI。"
  (interactive)
  (let ((root (ignore-errors (project-root (project-current)))))
    (dsh-tui nil (or root default-directory))))

;; ---------------------------------------------------------------------------
;; 按键：C-c a
;; ---------------------------------------------------------------------------
(defvar dsh-map (make-sparse-keymap) "DeepSeek Harness 前缀键。")
(define-key dsh-map (kbd "a") #'dsh-shell)
(define-key dsh-map (kbd "p") #'dsh-ask)
(define-key dsh-map (kbd "e") #'dsh-ask-region)
(define-key dsh-map (kbd "t") #'dsh-tui)
(define-key dsh-map (kbd "T") #'dsh-tui-project)
(global-set-key (kbd "C-c a") dsh-map)

(provide 'init-dsh)
;;; init-dsh.el ends here
