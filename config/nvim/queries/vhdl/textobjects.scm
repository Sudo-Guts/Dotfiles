[
  (entity_declaration)
  (architecture_definition)
  (package_declaration)
  (package_definition)
  (configuration_declaration)
] @guts.unit.outer

(architecture_definition (concurrent_block) @guts.unit.inner)

(process_statement (sequential_block) @block.inner) @block.outer

[
  (block_statement)
  (if_statement_block)
  (case_statement)
  (loop_statement)
] @block.outer

(subprogram_definition (sequential_block) @function.inner) @function.outer

[
  (for_generate_statement)
  (if_generate_statement)
  (case_generate_statement)
] @block.outer
