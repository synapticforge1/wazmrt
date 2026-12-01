;; C50 item 3, stage B: one module with every section kind, so one-byte corruptions reach every decoder
;; (`c50-words.ts`). Types (a function, a struct, an array), imports, functions, a table, a memory, a
;; global, exports, a start function, an element segment, data count, code (locals, a block, a
;; try_table, a load), data, and a tag.
(module
  (type $f (func (param i32 i64) (result i32)))
  (type $s (struct (field i32) (field (mut i64))))
  (type $a (array (mut i8)))
  (import "env" "g" (global $ig i32))
  (import "env" "f" (func $if (type $f)))
  (tag $t (param i32))
  (table $tab 2 funcref)
  (memory $m 1 2)
  (global $g (mut i32) (i32.const 7))
  (export "run" (func $run))
  (export "mem" (memory $m))
  (start $init)
  (elem (table $tab) (i32.const 0) func $run $init)
  (data (memory $m) (i32.const 16) "hello")
  (func $init)
  (func $run (param i32 i64) (result i32) (local f32 f64)
    (block $b (result i32)
      (try_table (catch $t $b)
        (drop (i32.load offset=4 (local.get 0))))
      (i32.const 3))))
