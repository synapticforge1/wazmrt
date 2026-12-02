;; A 2,000-element i8 array is 2,008 notional bytes, for the `--max-gc-bytes` ceiling (contract v43;
;; review BASIC-4: the flag must reach the instance). 1K refuses it, 4K allows it.
(module (type $b (array (mut i8))) (memory (export "memory") 1)
  (func (export "_start") (drop (array.new_default $b (i32.const 2000)))))
