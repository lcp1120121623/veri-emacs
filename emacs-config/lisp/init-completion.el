;;; init-completion.el --- corfu / cape / yasnippet -*- lexical-binding: t; -*-
;;; Code:

;;; ---------------------------------------------------------------- corfu
(when (require 'corfu nil t)
  (setq corfu-auto t                    ; 自动弹出补全
        corfu-auto-delay 0.25
        corfu-auto-prefix 2            ; 2 个字符即触发
        corfu-cycle t
        corfu-quit-at-boundary 'separator
        corfu-quit-no-match 'separator
        corfu-preselect 'prompt
        corfu-scroll-margin 5)
  (global-corfu-mode 1)
  ;; 终端/纯文本下也保持轻量
  (setq global-corfu-modes '((not erc-mode
                                 circe-mode
                                 help-mode
                                 ghelp-mode
                                 tagedit-mode
                                 prog-mode
                                 text-mode)
                             t))
  (setq tab-always-indent 'complete))

;;; ---------------------------------------------------------------- cape
;; cape 把 dabbrev、文件路径、关键字等接入 completion-at-point
(when (require 'cape nil t)
  (add-hook 'completion-at-point-functions #'cape-dabbrev)
  (add-hook 'completion-at-point-functions #'cape-file)
  ;; verilog-mode 自带关键字 CAPF（verilog-completion-at-point），交给 corfu 展示
  (define-key corfu-map (kbd "M-SPC") #'cape-dabbrev))

;;; ---------------------------------------------------------------- yasnippet
(when (require 'yasnippet nil t)
  (setq yas-snippet-dirs
        (list (expand-file-name "snippets" user-emacs-directory)))
  (yas-global-mode 1))

(provide 'init-completion)
;;; init-completion.el ends here
