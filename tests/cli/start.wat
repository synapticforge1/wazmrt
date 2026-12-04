;; A start function runs at instantiation, before _start (review round 10, basic F1): its proc_exit(13)
;; ends the run with 13. Before the fix the CLI skipped it and _start returned: exit 0.
(module
  (import "wasi_snapshot_preview1" "proc_exit" (func $x (param i32)))
  (memory (export "memory") 1)
  (func $s (call $x (i32.const 13)))
  (start $s)
  (func (export "_start")))
