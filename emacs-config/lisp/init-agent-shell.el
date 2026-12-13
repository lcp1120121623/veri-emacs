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
;; 自动切到「账户路由」模型：走网页已登录的凭据，不需要 API key
;;
;; 随附 acp profile 默认是 deepseek-official 路由 + deepseek-v4-flash，
;; 那条路由必须有 DEEPSEEK_API_KEY，否则每一轮都报
;;   no API key for provider route "deepseek-official"
;; 这里在会话初始化完成（init-finished）时按“名称子串”在 agent 上报的
;; 模型列表里找到对应项，并把它的 :value 原样喂回 session/set_config_option
;; ——值类型由 agent 决定，不猜是向量还是字符串。
;; ---------------------------------------------------------------------------
(defcustom fpga-dsh-model-label "V4.1-Flash"
  "启动 DeepSeek agent shell 后自动切换到的模型（按名称子串匹配）。
\"V4.1-Flash\" = deepseek-account 路由的 flash（便宜）；
\"V4-Pro\"     = 同路由的 pro（更强更贵）；nil 表示不自动切换。"
  :type '(choice (const :tag "不自动切换" nil) string))

(defun fpga-dsh-models ()
  "返回当前 shell 可用模型的 ((名称 . 值) ...)。"
  (let ((opt (agent-shell-config-option :id "model")))
    (mapcar (lambda (c) (cons (map-elt c :name) (map-elt c :value)))
            (map-elt opt :options))))

(defun fpga-dsh-prefer-account-model (&optional label)
  "把当前 agent-shell 的模型切到名称含 LABEL 的模型，返回名称。"
  (interactive)
  (let* ((label (or label fpga-dsh-model-label "V4.1-Flash"))
         (choices (map-elt (agent-shell-config-option :id "model") :options))
         (hit (seq-find (lambda (c)
                          (string-match-p (regexp-quote label)
                                          (or (map-elt c :name) "")))
                        choices)))
    (unless hit
      (user-error "没找到名称含 %s 的模型；可用：%s"
                  label (mapconcat (lambda (c) (map-elt c :name)) choices ", ")))
    (agent-shell-set-config-option-value
     :id "model"
     :value (map-elt hit :value)
     :on-success (lambda (_r) (message "DSH 模型已切到 %s（无需 API key）" (map-elt hit :name)))
     :on-failure (lambda (r) (message "模型切换失败：%S" r)))
    (map-elt hit :name)))

(defun fpga-dsh--switch-on-init (_event)
  "init-finished 回调：按 `fpga-dsh-model-label' 切换模型。"
  (when fpga-dsh-model-label
    (ignore-errors (fpga-dsh-prefer-account-model fpga-dsh-model-label))))

(defun fpga-dsh--subscribe-model-switch ()
  "在 DeepSeek 的 agent-shell 缓冲里订阅 init-finished。"
  (when (equal (map-elt (agent-shell-get-config (current-buffer)) :identifier)
               (quote deepseek))
    (agent-shell-subscribe-to :event (quote init-finished)
                              :on-event (function fpga-dsh--switch-on-init))))

(with-eval-after-load (quote agent-shell)
  (add-hook (quote agent-shell-mode-hook) (function fpga-dsh--subscribe-model-switch)))

;; ---------------------------------------------------------------------------
;; 入口
;; ---------------------------------------------------------------------------
(defun fpga-dsh-agent ()
  "启动 DeepSeek Harness 的 agent-shell（ACP）。"
  (interactive)
  (fpga-agent-shell--ensure-dsh-path)
  (unless (executable-find "dsh")
    (user-error "找不到 dsh：请确认 ~/.nvm/versions/node/*/bin 在 PATH，或 npm i -g @deepseek-ai/dsh"))
  (agent-shell-deepseek-start-agent))

;; C-c a s：与 init-dsh.el 的 C-c a a（headless REPL）、C-c a t（TUI）并列
(with-eval-after-load 'init-dsh
  (define-key dsh-map (kbd "s") #'fpga-dsh-agent))

;; 没加载 init-dsh 时也保证有键
(unless (lookup-key global-map (kbd "C-c a"))
  (define-key global-map (kbd "C-c a s") #'fpga-dsh-agent))

(provide 'init-agent-shell)
;;; init-agent-shell.el ends here
