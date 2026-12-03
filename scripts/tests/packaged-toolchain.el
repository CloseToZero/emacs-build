;;; packaged-toolchain.el --- Exercise a relocated compiler from Emacs -*- lexical-binding: t; -*-
;; SPDX-FileCopyrightText: 2026 Chen Zhexuan
;; SPDX-License-Identifier: MIT

(require 'treesit)
(require 'comp)

(let* ((work default-directory)
       (grammar (expand-file-name "grammar" work))
       (out (expand-file-name "grammars" work))
       (treesit-extra-load-path (list out))
       (treesit-language-source-alist `((json ,grammar))))
  (dolist (name '("cc" "c++"))
    (unless (file-equal-p (executable-find name) (expand-file-name (concat name ".exe")
                                                                  invocation-directory))
      (error "Not using the packaged %s compiler" name)))
  (treesit-install-language-grammar 'json out)
  ;; The installer reports some compilation failures as warnings. Require the new DLL and
  ;; exercise its parser rather than treating a successful batch exit as proof of installation.
  (unless (and (file-regular-p (expand-file-name "libtree-sitter-json.dll" out))
               (treesit-language-available-p 'json))
    (error "The freshly built JSON grammar is not available"))
  (with-temp-buffer
    (insert "{\"answer\":42}")
    (let* ((root (treesit-parser-root-node (treesit-parser-create 'json)))
           (object (treesit-node-child root 0 t))
           (value (treesit-node-child-by-field-name (treesit-node-child object 0 t) "value")))
      (unless (and (equal (treesit-node-type root) "document")
                   (equal (treesit-node-type value) "number")
                   (equal (treesit-node-text value) "42"))
        (error "Unexpected JSON parse tree: %S" root))))
  (let ((source (expand-file-name "native-probe.el" work))
        (output (expand-file-name "native-probe.eln" work)))
    (with-temp-file source
      (insert ";;; -*- lexical-binding: t; -*-\n(defun packaged-gcc-answer () 42)\n"))
    (native-compile source output)
    (load output nil t)
    (unless (and (native-comp-function-p (symbol-function 'packaged-gcc-answer))
                 (= (funcall 'packaged-gcc-answer) 42))
      (error "The native-compiled function did not run"))))
(princ "Tree-sitter grammar installation, JSON parsing and native compilation passed.\n")
