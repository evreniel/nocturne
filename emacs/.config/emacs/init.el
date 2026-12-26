;;; init.el --- Nocturne starter configuration -*- lexical-binding: t; -*-
;; Stow manages this file. Existing files are backed up by ./install.sh.
;; Emacs reads this file when ~/.emacs.el, ~/.emacs, and ~/.emacs.d/init.el
;; are absent.

(setq inhibit-startup-screen t
      initial-scratch-message nil
      use-short-answers t
      ring-bell-function 'ignore
      make-backup-files nil
      auto-save-default nil
      create-lockfiles nil
      scroll-conservatively 101
      scroll-margin 4
      sentence-end-double-space nil
      tab-width 4
      indent-tabs-mode nil
      fill-column 100
      column-number-mode t
      line-number-mode t
      display-line-numbers-type 'relative
      custom-file (expand-file-name "custom.el" user-emacs-directory))

(when (file-exists-p custom-file)
  (load custom-file nil 'nomessage))

(when (display-graphic-p)
  (when (fboundp 'menu-bar-mode)
    (menu-bar-mode -1))
  (when (fboundp 'tool-bar-mode)
    (tool-bar-mode -1))
  (when (fboundp 'scroll-bar-mode)
    (scroll-bar-mode -1))
  (when (find-font (font-spec :family "JetBrainsMono Nerd Font"))
    (set-face-attribute 'default nil
                        :family "JetBrainsMono Nerd Font"
                        :height 140)))

(global-display-line-numbers-mode 1)
(show-paren-mode 1)
(electric-pair-mode 1)
(electric-indent-mode 1)
(delete-selection-mode 1)
(global-auto-revert-mode 1)
(savehist-mode 1)
(recentf-mode 1)

(add-to-list 'custom-theme-load-path
             (expand-file-name "themes" user-emacs-directory))
(when (file-exists-p
       (expand-file-name "themes/nocturne-crimson-theme.el" user-emacs-directory))
  (load-theme 'nocturne-crimson t))

(global-set-key (kbd "C-s") #'save-buffer)
(global-set-key (kbd "C-c w") #'delete-trailing-whitespace)
(global-set-key (kbd "C-c b") #'ibuffer)
(when (fboundp 'windmove-default-keybindings)
  (windmove-default-keybindings))

;; Recommended packages (install with M-x package-install):
;;   vertico, orderless, consult, marginalia  minibuffer completion
;;   corfu, cape                              in-buffer completion
;;   magit                                    git interface
;;   projectile                               project management
;;   which-key                                keybinding hints
;;   helpful                                  improved documentation
;;   org-roam                                 note taking
