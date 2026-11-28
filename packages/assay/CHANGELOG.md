## 0.1.0

- First release: the analyzer plugin of assay, which judges Dart and Flutter code in the editor and in `dart analyze`.
- 147 rules, each blocking or advisory. Ten of them look for security flaws, each with a security class.
- 47 rules have a fix, which the editor offers as a quick fix at the violation.
- Seven metrics: cyclomatic complexity, cognitive complexity, function length, nesting depth, parameter count, methods per class and file length. Six have a limit rule.
- Rules are tuned under the `assay:` key of `analysis_options.yaml`, and suppressed with `// ignore: assay/<rule>` under a comment that gives the reason.
- Every rule links to its page at https://assay-docs.vercel.app/rules/.
