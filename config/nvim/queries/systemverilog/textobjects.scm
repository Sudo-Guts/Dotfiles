;; extends

[
  (module_declaration)
  (interface_declaration)
  (package_declaration)
  (class_declaration)
] @guts.unit.outer

[
  (always_construct)
  (initial_construct)
  (final_construct)
] @block.outer

[
  (function_declaration)
  (task_declaration)
] @function.outer

[
  (generate_region)
  (loop_generate_construct)
  (conditional_generate_construct)
] @block.outer
