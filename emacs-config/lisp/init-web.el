;;; init-web.el --- Emacs 内置 WebKit 浏览器（xwidget） -*- lexical-binding: t; -*-
;;
;; 前提：Emacs 编译时开启 --with-xwidgets 且系统有 libwebkit2gtk-4.1
;;       本机 AppEmacs 已于 2026-12-13 重新 configure + make install 支持 xwidgets。
;;
;; 用法：
;;   C-c w        输入 URL，在 Emacs 缓冲区内渲染网页
;;   C-c W        打开本机 DSH Web 控制台（3080），自动套用"精简渲染"
;;   M-x browse-url / 其它包里的 C-c C-o 也会走内嵌浏览器
;;
;; 卡顿优化（见 README「内嵌浏览器」一节）：
;;   * L（在 xwidget 缓冲里）给当前页注入 fpga-web-lite-css：
;;     关闭 animation / transition / backdrop-filter / filter / box-shadow / 背景图，
;;     这几项在软件渲染下每帧都要重算，是输入延迟的主因；
;;   * - / + 缩放（xwidget-webkit-zoom-out/in），像素少了重绘就快；
;;   * 环境变量 WEBKIT_DISABLE_COMPOSITING_MODE=1 可强制走非合成渲染，视驱动而定。
;;
;;; Code:

(require 'xwidget nil t)

(defcustom fpga-web-lite-css
  "(()=>{const s=document.createElement('style');s.id='fpga-lite';s.textContent=`*,*::before,*::after{
animation:none!important;-webkit-animation:none!important;
transition:none!important;-webkit-transition:none!important;
backdrop-filter:none!important;-webkit-backdrop-filter:none!important;
filter:none!important;-webkit-filter:none!important;
box-shadow:none!important;text-shadow:none!important}
html,body{background-image:none!important;background-color:#14161a!important}`;
document.head.appendChild(s);return 'fpga-lite-ok'})()"
  "精简渲染用的 JS。默认关闭动画、模糊、滤镜、阴影与背景图。
适用于软件渲染下输入卡顿的复杂页面（DSH 控制台这类带大背景图 + backdrop-filter 的 SPA）。"
  :type 'string)

(when (featurep 'xwidget)

  ;; 让 browse-url 系列命令（org 链接、C-c C-o 等）打开内嵌 WebKit
  (setq browse-url-browser-function 'xwidget-webkit-browse-url)

  (defun fpga-web--session ()
    "返回当前缓冲区的 WebKit 会话。"
    (or (xwidget-webkit-current-session)
        (user-error "当前缓冲区没有 WebKit 会话（先用 C-c w 打开网页）")))

  (defun fpga-web-apply-lite ()
    "给当前 WebKit 页面注入精简 CSS，显著降低重绘开销。"
    (interactive)
    (unless (derived-mode-p 'xwidget-webkit-mode)
      (user-error "不在 xwidget-webkit 缓冲区"))
    (xwidget-webkit-execute-script (fpga-web--session) fpga-web-lite-css)
    (message "已注入精简渲染（动画/模糊/阴影/背景图已关闭）；- 键可再缩小页面"))

  (defun fpga-web--apply-lite-later (buffer)
    "在页面加载后给 BUFFER 注入精简 CSS（失败静默）。"
    (run-at-time 3 nil
                 (lambda ()
                   (when (buffer-live-p buffer)
                     (with-current-buffer buffer
                       (ignore-errors (fpga-web-apply-lite)))))))

  (defun fpga-web (url &optional lite)
    "在 Emacs 内嵌 WebKit 中打开 URL；LITE 非 nil 时套用精简渲染。"
    (interactive "sURL: \nP")
    (let ((buf (xwidget-webkit-browse-url
                (if (string-match-p "\\`[a-zA-Z][a-zA-Z0-9+.-]*://" url)
                    url
                  (concat "http://" url)))))
      (when lite (fpga-web--apply-lite-later buf))))

  (defun fpga-web-dsh (&optional port)
    "打开本机 DSH Web 控制台（默认端口 3080），并自动套用精简渲染。"
    (interactive "P")
    (let ((buf (xwidget-webkit-browse-url
                (format "http://127.0.0.1:%s/" (or port 3080)))))
      (fpga-web--apply-lite-later buf)))

  (defun fpga-web-eww ()
    "退回内置文本浏览器 eww（不执行 JS，适合看文档/静态页）。"
    (interactive)
    (call-interactively #'eww))

  (define-key global-map (kbd "C-c w") #'fpga-web)
  (define-key global-map (kbd "C-c W") #'fpga-web-dsh)

  (with-eval-after-load 'xwidget
    (define-key xwidget-webkit-mode-map (kbd "C-c C-l") #'xwidget-webkit-reload)
    (define-key xwidget-webkit-mode-map (kbd "L") #'fpga-web-apply-lite)))

(provide 'init-web)
;;; init-web.el ends here
