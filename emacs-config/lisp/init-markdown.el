;;; init-markdown.el --- Markdown 内嵌预览（xwidget） -*- lexical-binding: t; -*-
;;
;; 把 .md 渲染成 GitHub 风格 HTML，直接在内嵌 WebKit（xwidget）里打开，
;; 类似 VSCode 的 Ctrl+Shift+V。转换器用 npm 的 marked（GFM：表格、任务列表、
;; 删除线），样式见 markdown/github.css。
;;
;; 键位（C-c m 前缀）：
;;   C-c m p   预览 / 刷新（已打开时原地刷新，不新开缓冲）
;;   C-c m e   导出同名 .html（CSS 内联，单文件可直接发给别人）
;;   C-c m o   用外部浏览器打开预览页
;;   C-c m a   开关「保存自动刷新」
;;
;; 依赖：npm i -g marked
;;
;;; Code:

(require 'browse-url)

(defgroup fpga-markdown nil
  "Markdown 预览。"
  :group 'text)

(defcustom fpga-markdown-command "marked"
  "Markdown 转 HTML 的命令。要求从 stdin 读、向 stdout 写。
`marked`（npm i -g marked）、`pandoc`、`cmark` 都满足这个约定。"
  :type 'string)

(defcustom fpga-markdown-css
  (expand-file-name "markdown/github.css" user-emacs-directory)
  "预览用样式表。内嵌预览以 <link> 引用，导出时内联进 HTML。"
  :type 'file)

(defcustom fpga-markdown-auto-refresh t
  "非 nil 时，markdown-mode 缓冲区默认启用「保存自动刷新预览」。"
  :type 'boolean)

(defcustom fpga-markdown-preview-backend 'auto
  "预览后端。
auto   图形会话且有 xwidget 时用内嵌 WebKit，否则退回外部浏览器；
xwidget 强制内嵌 WebKit；
browser 强制外部浏览器。"
  :type '(choice (const auto) (const xwidget) (const browser)))

(defvar-local fpga-markdown--session nil
  "当前 Markdown 缓冲区的预览 WebKit 会话。")

(declare-function markdown-standalone "markdown-mode" (&optional output-buffer-name))
(declare-function xwidget-webkit-browse-url "xwidget" (url &optional new-session))
(declare-function xwidget-webkit-execute-script "xwidget" (session script &optional callback))
(declare-function xwidget-live-p "xwidget" (xwidget))
(declare-function xwidget-buffer "xwidget" (xwidget))
(declare-function xwidget-webkit-last-session "xwidget" ())
(declare-function browse-url-default-browser "browse-url" (url &rest args))

;; markdown-mode 到首次预览才加载；先声明为 special，保证 let 是动态绑定、
;; 也让字节编译不报“free variable”。
(defvar markdown-command)
(defvar markdown-css-paths)
(defvar markdown-xhtml-header-content)

;;; ---------------------------------------------------------------------------
;;; 渲染
;;; ---------------------------------------------------------------------------
(defun fpga-markdown--tool ()
  "确认转换命令存在，返回其绝对路径。"
  (or (executable-find fpga-markdown-command)
      (user-error "找不到 %s：先执行 npm i -g marked，或改 fpga-markdown-command"
                  fpga-markdown-command)))

(defun fpga-markdown--css-string ()
  "读入样式表内容；文件不存在时返回空串。"
  (if (file-exists-p fpga-markdown-css)
      (with-temp-buffer
        (insert-file-contents fpga-markdown-css)
        (buffer-string))
    ""))

(defun fpga-markdown--html-file (&optional buffer)
  "BUFFER 对应的预览 HTML 文件路径。
用文件名哈希命名，固定在临时目录，重复预览不会堆文件。"
  (let* ((buffer (or buffer (current-buffer)))
         (key (or (buffer-file-name buffer) (buffer-name buffer))))
    (expand-file-name (format "fpga-md-%s.html" (substring (md5 key) 0 12))
                      (temporary-file-directory))))

(defun fpga-markdown--render-to (file &optional inline-css)
  "把当前缓冲区渲染成独立 HTML 写入 FILE。
INLINE-CSS 非 nil 时把样式内联（导出用），否则以 <link> 引用。"
  (require 'markdown-mode)
  (fpga-markdown--tool)
  (let* ((markdown-command fpga-markdown-command)
         (markdown-css-paths
          (unless inline-css
            (and (file-exists-p fpga-markdown-css)
                 (list fpga-markdown-css))))
         (markdown-xhtml-header-content
          (if inline-css
              (format "<style>\n%s\n</style>\n" (fpga-markdown--css-string))
            ""))
         (out (markdown-standalone "*fpga-md-html*")))
    (with-current-buffer out
      (write-region (point-min) (point-max) file nil 'no-message))
    (kill-buffer out)
    file))

(defun fpga-markdown-render (&optional buffer)
  "渲染 BUFFER（默认当前缓冲区）到预览文件，返回文件路径。"
  (with-current-buffer (or buffer (current-buffer))
    (fpga-markdown--render-to (fpga-markdown--html-file))))

;;; ---------------------------------------------------------------------------
;;; 打开 / 刷新
;;; ---------------------------------------------------------------------------
(defun fpga-markdown--xwidget-p ()
  "当前环境是否用内嵌 WebKit 预览。"
  (pcase fpga-markdown-preview-backend
    ('browser nil)
    ('xwidget (and (fboundp 'xwidget-webkit-browse-url) t))
    (_ (and (fboundp 'xwidget-webkit-browse-url)
            (display-graphic-p)))))

(defun fpga-markdown--open-xwidget (url)
  "在右侧窗口打开内嵌 WebKit，记住会话供后续刷新。"
  ;; `xwidget-webkit-browse-url' 建会话后会自动 switch-to-buffer，
  ;; 用 save-window-excursion 还原窗口，再自己决定放到右侧。
  (save-window-excursion
    (xwidget-webkit-browse-url url t))
  (let* ((session (xwidget-webkit-last-session))
         (buf (and session (xwidget-buffer session))))
    (setq fpga-markdown--session session)
    (if (buffer-live-p buf)
        (display-buffer buf '((display-buffer-reuse-window
                               display-buffer-in-direction)
                              (direction . right)))
      (user-error "内嵌 WebKit 会话创建失败，可改用 C-c m o 在浏览器打开"))))

;;;###autoload
(defun fpga-markdown-preview ()
  "渲染当前 Markdown 并在 Emacs 内嵌 WebKit 中预览；已打开则原地刷新。"
  (interactive)
  (unless (derived-mode-p 'markdown-mode)
    (user-error "当前缓冲区不是 markdown-mode"))
  (let* ((file (fpga-markdown-render))
         (url (browse-url-file-url file)))
    (cond
     ((fpga-markdown--xwidget-p)
      (condition-case err
          (progn
            (if (and fpga-markdown--session
                     (xwidget-live-p fpga-markdown--session))
                (xwidget-webkit-execute-script fpga-markdown--session
                                               "location.reload(true)")
              (fpga-markdown--open-xwidget url))
            (message "Markdown 预览：%s" (file-name-nondirectory file)))
        (error
         (browse-url-default-browser url)
         (message "内嵌预览失败（%s），已改用外部浏览器"
                  (error-message-string err)))))
     (t
      (browse-url-default-browser url)
      (message "已在外部浏览器打开：%s" file)))
    file))

;;;###autoload
(defun fpga-markdown-open-browser ()
  "渲染后用外部浏览器打开预览页（内嵌 WebKit 不可用时的备选）。"
  (interactive)
  (let ((file (fpga-markdown-render)))
    (browse-url-default-browser (browse-url-file-url file))
    (message "外部浏览器：%s" file)))

;;;###autoload
(defun fpga-markdown-export-html ()
  "把当前 Markdown 导出为同名 .html（样式内联），返回文件名。"
  (interactive)
  (unless (buffer-file-name)
    (user-error "当前缓冲区没有关联文件"))
  (let ((out (concat (file-name-sans-extension (buffer-file-name)) ".html")))
    (when (and (file-exists-p out)
               (not (y-or-n-p (format "%s 已存在，覆盖？" out))))
      (user-error "已取消"))
    (fpga-markdown--render-to out t)
    (message "已导出：%s" out)
    out))

;;; ---------------------------------------------------------------------------
;;; 保存自动刷新
;;; ---------------------------------------------------------------------------
(defun fpga-markdown--refresh-on-save ()
  "保存时重渲染并刷新已打开的预览。"
  (when (and (derived-mode-p 'markdown-mode)
             fpga-markdown--session
             (xwidget-live-p fpga-markdown--session))
    (condition-case err
        (progn
          (fpga-markdown-render)
          (xwidget-webkit-execute-script fpga-markdown--session
                                         "location.reload(true)"))
      (error (message "Markdown 预览刷新失败：%s" (error-message-string err))))))

(define-minor-mode fpga-markdown-autorefresh-mode
  "保存 Markdown 时自动刷新内嵌预览。"
  :lighter " md"
  (if fpga-markdown-autorefresh-mode
      (add-hook 'after-save-hook #'fpga-markdown--refresh-on-save nil t)
    (remove-hook 'after-save-hook #'fpga-markdown--refresh-on-save t)))

(defun fpga-markdown--setup-buffer ()
  "markdown-mode 缓冲区初始化：按需打开保存自动刷新。"
  (when fpga-markdown-auto-refresh
    (fpga-markdown-autorefresh-mode 1)))

(add-hook 'markdown-mode-hook #'fpga-markdown--setup-buffer)

;;; ---------------------------------------------------------------------------
;;; 按键：C-c m
;;; ---------------------------------------------------------------------------
(defvar fpga-markdown-map (make-sparse-keymap) "Markdown 预览前缀键。")
(define-key fpga-markdown-map (kbd "p") #'fpga-markdown-preview)
(define-key fpga-markdown-map (kbd "e") #'fpga-markdown-export-html)
(define-key fpga-markdown-map (kbd "o") #'fpga-markdown-open-browser)
(define-key fpga-markdown-map (kbd "a") #'fpga-markdown-autorefresh-mode)
(global-set-key (kbd "C-c m") fpga-markdown-map)

;; 让 markdown-mode 自带的 C-c C-c p（preview）也用 marked + 同一份样式
(with-eval-after-load 'markdown-mode
  (setq markdown-command fpga-markdown-command)
  (when (and (null markdown-css-paths)
             (file-exists-p fpga-markdown-css))
    (setq markdown-css-paths (list fpga-markdown-css))))

(provide 'init-markdown)
;;; init-markdown.el ends here
