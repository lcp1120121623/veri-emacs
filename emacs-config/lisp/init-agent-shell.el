;;; init-agent-shell.el --- 用 agent-shell (ACP) 接入 DeepSeek Harness -*- lexical-binding: t; -*-
;;
;; agent-shell (xenodium) 是 ACP (Agent Client Protocol) 的 Emacs 客户端，
;; 自带 DeepSeek Harness 配置：agent-shell-deepseek.el 里
;;   agent-shell-deepseek-acp-command = ("dsh" "--profile" "acp")
;; 也就是说 agent-shell ⇄ `dsh acp`（stdio JSON-RPC）⇄ DSH agent。
;;
;; 相比本仓库 init-dsh.el 的 headless REPL，agent-shell 提供：
;;   工具调用卡片、权限审批、diff 展示、会话列表/恢复、MCP 服务器、
;;   斜杠命令、文件/图片附件、多 agent 切换。
;;
;; 用法：
;;   C-c a s    启动 DeepSeek Harness agent shell
;;   M-x agent-shell   选择任意已装 agent（含 DeepSeek）
;;
;; 认证：
;;   * 首选环境变量 DEEPSEEK_API_KEY（Emacs 启动时继承）；
;;   * 或设置 agent-shell-deepseek-authentication（见下）；
;;   * dsh 已在 GUI 登录过时，`dsh --profile acp` 通常也能用到已存凭据。
;;
;;; Code:

;; ---------------------------------------------------------------------------
;; 让 GUI 启动的 Emacs 也能找到 nvm 里的 dsh
;; ---------------------------------------------------------------------------
(defun fpga-agent-shell--ensure-dsh-path ()
  "把可能含 dsh 的目录补进 `exec-path' 与 PATH。"
  (let ((candidates
         (append
          (file-expand-wildcards (expand-file-name "~/.nvm/versions/node/*/bin"))
          (list (expand-file-name "~/.local/bin")
                (expand-file-name "~/bin")
                "/usr/local/bin"))))
    (dolist (dir candidates)
      (when (and (file-directory-p dir)
                 (file-executable-p (expand-file-name "dsh" dir))
                 (not (member dir exec-path)))
        (add-to-list 'exec-path dir)
        (setenv "PATH" (concat dir ":" (getenv "PATH")))))))

(fpga-agent-shell--ensure-dsh-path)

;; ---------------------------------------------------------------------------
;; DeepSeek Harness 配置
;; ---------------------------------------------------------------------------
(with-eval-after-load 'agent-shell-deepseek
  ;; 默认就是 ("dsh" "--profile" "acp")，这里显式写出来方便改
  (setq agent-shell-deepseek-acp-command '("dsh" "--profile" "acp"))

  ;; 可选：想让 agent-shell 显式传 key，而不是依赖继承的环境变量
  ;; (setq agent-shell-deepseek-authentication
  ;;       (agent-shell-deepseek-make-authentication
  ;;        :api-key (lambda () (string-trim (shell-command-to-string "cat ~/.config/dsh/api-key")))))

  ;; 模型路由在下面的 fpga-dsh-prefer-account-model 里自动切换，见后。
  )

;; ---------------------------------------------------------------------------
;; 切到「账户路由」模型：走网页已登录凭据，不需要 DEEPSEEK_API_KEY
;;
;; 随附 acp profile 默认 deepseek-official 路由，必须有 key；这里在会话就绪后
;; 从 agent 上报的 model 选项里挑 deepseek-account 的值原样回传（不猜值类型）。
;; 不依赖 agent-shell-mode-hook（那条路可能没被触发），改为启动后轮询就绪。
;; ---------------------------------------------------------------------------
(defvar fpga-dsh-last-switch nil
  "最近一次切模型时 agent 回报的 current-value，排查用。")

(defcustom fpga-dsh-model-label "V4.1-Flash"
  "优先选择名称含此子串的模型；找不到时退回任意 deepseek-account 路由模型。"
  :type 'string)

(defun fpga-dsh-model-options ()
  "返回当前会话的 model 选项列表（agent 上报的原始结构）。"
  (map-elt (agent-shell-config-option :id "model") :options))

(defun fpga-dsh-prefer-account-model (&optional label)
  "把当前 shell 的模型切到 account 路由，返回切到的名称。
优先按 LABEL 匹配名称；匹配不到就取任意 value 含 deepseek-account 的项。"
  (interactive)
  (let* ((label (or label fpga-dsh-model-label "V4.1-Flash"))
         (opts (fpga-dsh-model-options))
         (hit (or (seq-find (lambda (c)
                              (string-match-p (regexp-quote label)
                                              (format "%s" (or (map-elt c :name) ""))))
                            opts)
                  (seq-find (lambda (c)
                              (string-match-p "deepseek-account"
                                              (format "%S" (map-elt c :value))))
                            opts))))
    (unless hit
      (user-error "没有 account 路由的模型；可选：%s"
                  (mapconcat (lambda (c) (format "%s=%S" (map-elt c :name) (map-elt c :value)))
                             opts " | ")))
    (agent-shell-set-config-option-value
     :id "model"
     :value (map-elt hit :value)
     :on-success (lambda (r)
                   (setq fpga-dsh-last-switch
                         (or (map-nested-elt r '(:config-option :current-value))
                             (map-nested-elt r '(:config-option :value))))
                   (message "DSH 模型 → %s（agent 回报：%S）"
                            (map-elt hit :name) fpga-dsh-last-switch))
     :on-failure (lambda (r) (message "DSH 模型切换失败：%S" r)))
    (map-elt hit :name)))

(defun fpga-dsh-status ()
  "打印当前 agent-shell 的状态，排查用。"
  (interactive)
  (message "initialized=%s 当前=%S 切换回报=%S 可用=%S"
           (ignore-errors (agent-shell-initialized-p))
           (ignore-errors (agent-shell-config-option-value :id "model"))
           fpga-dsh-last-switch
           (ignore-errors (mapcar (lambda (c) (format "%s" (map-elt c :name)))
                                  (fpga-dsh-model-options)))))

(defun fpga-dsh--shell-buffer ()
  "返回当前存在的 agent-shell 缓冲（优先 agent-shell 自己的解析器）。"
  (or (ignore-errors (agent-shell-shell-buffer :no-error t))
      (seq-find (lambda (b)
                  (with-current-buffer b (derived-mode-p 'agent-shell-mode)))
                (buffer-list))))

(defun fpga-dsh--arm-switch (buf &optional tries)
  "轮询 BUF 直到就绪，然后切模型。TRIES 为剩余次数（0.5s/次）。"
  (let ((tries (or tries 120)))
    (when (and (buffer-live-p buf)
               (with-current-buffer buf (derived-mode-p 'agent-shell-mode)))
      (with-current-buffer buf
        (cond
         ((ignore-errors (agent-shell-initialized-p))
          (condition-case e
              (fpga-dsh-prefer-account-model)
            (error (message "DSH 切模型失败：%S（可 M-x fpga-dsh-status 查看）" e))))
         ((> tries 0)
          (run-at-time 0.5 nil #'fpga-dsh--arm-switch buf (1- tries)))
         (t (message "DSH 会话 60 秒内未就绪，未切模型")))))))

;; ---------------------------------------------------------------------------
;; 入口
;; ---------------------------------------------------------------------------
(defun fpga-dsh-agent ()
  "启动 DeepSeek Harness 的 agent-shell（ACP），就绪后自动切 account 路由模型。"
  (interactive)
  (fpga-agent-shell--ensure-dsh-path)
  (unless (executable-find "dsh")
    (user-error "找不到 dsh：确认 ~/.nvm/versions/node/*/bin 在 PATH，或 npm i -g @deepseek-ai/dsh"))
  (agent-shell-deepseek-start-agent)
  (let ((buf (fpga-dsh--shell-buffer)))
    (if buf
        (progn (message "等待会话就绪后切模型（%s）" (buffer-name buf))
               (fpga-dsh--arm-switch buf))
      (message "没找到 agent-shell 缓冲，未安排切模型"))))

;; C-c a s：与 init-dsh.el 的 C-c a a（headless REPL）、C-c a t（TUI）并列。
;; init-dsh 先加载，这里直接往 dsh-map 里塞；万一没加载则自建前缀。
(if (boundp 'dsh-map)
    (define-key dsh-map (kbd "s") #'fpga-dsh-agent)
  (define-key global-map (kbd "C-c a s") #'fpga-dsh-agent))

(provide 'init-agent-shell)
;;; init-agent-shell.el ends here
