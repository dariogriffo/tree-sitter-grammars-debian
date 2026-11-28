;;; check.el --- the Emacs gate for the grammar packages  -*- lexical-binding: t -*-
;;
;; emacs -Q --batch -l check.el SAMPLES-DIR [LANG...]
;;
;; For each grammar (all of them, or the LANGs given), with the packages
;; installed system-wide:
;;   1. Emacs loads it from the library path (the ABI is one it accepts);
;;   2. it parses the language's sample without an error node;
;;   3. where this Emacs has a tree-sitter major mode for the language, the
;;      mode starts on the sample, every one of its font-lock queries compiles
;;      and runs against this grammar (a query naming a node or field the
;;      grammar no longer has is the usual breakage when a grammar moves on),
;;      and fontifying and indenting the whole sample signal nothing.
;; Prints "RESULT <lang> PASS|FAIL <why>" per grammar; exits 1 on any FAIL.

(require 'treesit)

(defconst check-grammars
  ;; lang        sample             mode (nil: no mode of its own)
  '((bash        "bash.sh"          bash-ts-mode)
    (c           "c.c"              c-ts-mode)
    (cpp         "cpp.cpp"          c++-ts-mode)
    (cmake       "CMakeLists.txt"   cmake-ts-mode)
    (css         "css.css"          css-ts-mode)
    (dockerfile  "Dockerfile"       dockerfile-ts-mode)
    (elixir      "elixir.ex"        elixir-ts-mode)
    (heex        "heex.heex"        heex-ts-mode)
    (go          "go.go"            go-ts-mode)
    (gomod       "go.mod"           go-mod-ts-mode)
    (html        "html.html"        html-ts-mode)
    (java        "java.java"        java-ts-mode)
    (javascript  "javascript.js"    js-ts-mode)
    (jsdoc       "jsdoc.jsdoc"      nil)
    (json        "json.json"        json-ts-mode)
    (lua         "lua.lua"          lua-ts-mode)
    (php         "php.php"          php-ts-mode)
    (phpdoc      "phpdoc.phpdoc"    nil)
    (python      "python.py"        python-ts-mode)
    (ruby        "ruby.rb"          ruby-ts-mode)
    (rust        "rust.rs"          rust-ts-mode)
    (toml        "toml.toml"        toml-ts-mode)
    (typescript  "typescript.ts"    typescript-ts-mode)
    (tsx         "tsx.tsx"          tsx-ts-mode)
    (yaml        "yaml.yaml"        yaml-ts-mode)))

(defvar check-failures 0)

(defconst check-known
  ;; ((LANG . FEATURE) ...) from known-failures.txt, for this Emacs
  (with-temp-buffer
    (insert-file-contents (expand-file-name "known-failures.txt"
                                            (file-name-directory load-file-name)))
    (let (out)
      (dolist (line (split-string (buffer-string) "\n"))
        (let ((fields (split-string (replace-regexp-in-string "#.*" "" line))))
          (when (and (= (length fields) 3)
                     (member (car fields) (list "*" (number-to-string emacs-major-version))))
            (push (cons (intern (nth 1 fields)) (intern (nth 2 fields))) out))))
      out))
  "Font-lock rules broken on Emacs's side, which no grammar version fixes.")

(defvar check-notes nil
  "What the current grammar's check found that is not a failure.")

(defun check-mode-loaded-p (mode)
  "Non-nil when MODE exists in this Emacs, loading its autoload if needed."
  (and (fboundp mode)
       (condition-case nil
           (progn (autoload-do-load (symbol-function mode) mode) t)
         (error nil))))

(defun check-one (lang file mode)
  "Return nil when LANG passes on FILE (with MODE), else the reason."
  (catch 'fail
    (let ((avail (treesit-language-available-p lang t)))
      (unless (car avail)
        (throw 'fail (format "not loadable: %S" (cdr avail)))))
    (with-temp-buffer
      (insert-file-contents file)
      (let ((root (treesit-parser-root-node (treesit-parser-create lang))))
        (when (treesit-node-check root 'has-error)
          (throw 'fail (format "the sample parses with errors: %s"
                               (treesit-node-string root))))))
    (when (and mode (check-mode-loaded-p mode))
      (let ((buf (find-file-noselect file)))
        (unwind-protect
            (with-current-buffer buf
              (let ((warning-minimum-log-level :error))
                (condition-case err (funcall mode)
                  (error (throw 'fail (format "%s: %S" mode err)))))
              (unless (treesit-parser-list)
                (throw 'fail (format "%s did not start tree-sitter" mode)))
              ;; Every feature up to the highest level, then each query the
              ;; mode enables. Disabled ones never run (typescript-ts-mode
              ;; carries jsx rules it only enables for tsx).
              (setq-local treesit-font-lock-level 4)
              (treesit-font-lock-recompute-features)
              (let (keep)
                (dolist (setting treesit-font-lock-settings)
                  (let* ((query (nth 0 setting))
                         (qlang (treesit-query-language query))
                         (known (member (cons qlang (nth 2 setting)) check-known))
                         (broken (and (nth 1 setting)
                                      (condition-case err
                                          (progn (treesit-query-capture
                                                  (treesit-buffer-root-node qlang) query)
                                                 nil)
                                        (error err)))))
                    (cond
                     ((and broken known)
                      (push (format "known: %s %s" qlang (nth 2 setting)) check-notes))
                     (broken
                      (throw 'fail (format "%s font-lock query (%s, feature %s): %S"
                                           mode qlang (nth 2 setting) broken)))
                     (t
                      (when (and known (nth 1 setting))
                        (push (format "STALE known-failures entry: %s %s now works"
                                      qlang (nth 2 setting))
                              check-notes))
                      (push setting keep)))))
                ;; Fontify without the known-broken rules, as the mode would
                ;; with those features turned off
                (setq-local treesit-font-lock-settings (nreverse keep)))
              (condition-case err
                  (font-lock-ensure)
                (error (throw 'fail (format "%s fontify: %S" mode err))))
              (condition-case err
                  (indent-region (point-min) (point-max))
                (error (throw 'fail (format "%s indent: %S" mode err)))))
          (with-current-buffer buf (set-buffer-modified-p nil))
          (kill-buffer buf))))
    nil))

(let* ((dir (file-name-as-directory (pop command-line-args-left)))
       (only (mapcar #'intern command-line-args-left)))
  (setq command-line-args-left nil)
  (message "Emacs %s, libtree-sitter ABI %s" emacs-version
           (if (fboundp 'treesit-library-abi-version) (treesit-library-abi-version) "?"))
  (dolist (g check-grammars)
    (pcase-let ((`(,lang ,file ,mode) g))
      (when (or (null only) (memq lang only))
        (setq check-notes nil)
        (let ((why (check-one lang (expand-file-name file dir) mode)))
          (if why
              (progn (setq check-failures (1+ check-failures))
                     (message "RESULT %s FAIL %s" lang why))
            (message "RESULT %s PASS%s%s" lang
                     (cond ((null mode) " (load and parse; no mode of its own)")
                           ((check-mode-loaded-p mode) (format " (%s)" mode))
                           (t (format " (load and parse; this Emacs has no %s)" mode)))
                     (if check-notes
                         (format " [%s]" (mapconcat #'identity (nreverse check-notes) "; "))
                       "")))))))
  (kill-emacs (if (> check-failures 0) 1 0)))
