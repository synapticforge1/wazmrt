;; proc_exit(n) is the exit status n & 0xff (contract 2.3; review round 10, basic F2): 256 exits 0.
;; Before the fix it exited 1, a failure.
(module
  (import "wasi_snapshot_preview1" "proc_exit" (func $x (param i32)))
  (memory (export "memory") 1)
  (func (export "_start") (call $x (i32.const 256))))
