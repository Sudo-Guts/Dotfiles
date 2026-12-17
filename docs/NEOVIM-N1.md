# N1 — Edición avanzada y HDL

Neovim conserva el tema Catppuccin Mocha y las asignaciones de GKS.
`lazy-lock.json` fija las revisiones de los plugins. El instalador
de Dotfiles restaura esas revisiones y `dotfiles check --nvim` comprueba
el lockfile, los parsers y las pruebas de edición con los servidores LSP.
Una sesión normal carga los plugins cuando los necesita.

## Atajos

| Atajo | Acción |
| --- | --- |
| Leader t w | Activar o desactivar los espacios automáticos en la ventana actual |
| Leader t c | Mostrar u ocultar el contexto de Tree-sitter |
| Leader n n / n p | Unidad HDL o función siguiente / anterior |
| Leader n b / n B | Bloque siguiente / anterior |
| Leader c o | Abrir o cerrar el esquema de Aerial |
| Leader c n | Renombrar el símbolo LSP con vista previa |
| Leader c r | Renombrar con el flujo LSP existente |
| Leader f t | Buscar TODO, FIXME y otras marcas con Telescope |
| gza / gzd / gzr | Añadir, eliminar o reemplazar delimitadores |
| gzf / gzF / gzh | Buscar a la derecha, buscar a la izquierda o marcar delimitadores |

MiniPairs inserta los pares en modo Insertar. Which-key presenta los
grupos de estructura y delimitadores. En modo visual o tras un operador,
MiniAi ofrece `aF`/`iF` para funciones, `aB`/`iB` para bloques y `aU`
para unidades HDL. `iU` selecciona la sección concurrente de una
arquitectura VHDL. Para seleccionar el interior de un módulo Verilog o
SystemVerilog se puede elegir un bloque con `iB`. `aU` abarca el módulo.
Los objetos dependen de las consultas disponibles para el parser activo.

## HDL

| Lenguaje | Estructura y contexto | Símbolos y renombrado |
| --- | --- | --- |
| Verilog y SystemVerilog | Comparten el parser `systemverilog`. Las consultas locales añaden contexto de módulos y de bloques procedurales, saltos y selección de unidades. | Aerial usa las consultas de Tree-sitter. El renombrado usa el proyecto y la lista de archivos de Verible. |
| VHDL | Contexto de entidades, arquitecturas y procesos. Las consultas locales añaden objetos de texto y saltos de bloques y unidades. | Aerial añade los procesos que tienen etiqueta. El renombrado depende del proyecto y de las bibliotecas conocidas por `vhdl_ls`. |
| C, C++ y Python | Usan las consultas suministradas por los plugins para funciones, bloques y contexto. | Aerial utiliza Tree-sitter y puede recurrir a LSP. El renombrado usa clangd o Pyright. |

El mapa de renombrado con vista previa comprueba `textDocument/rename`
en el buffer. Las ediciones las determina el servidor y pueden abarcar
varios archivos. La disponibilidad de una consulta no garantiza que
todos los dialectos, macros o construcciones del lenguaje estén
representados en el esquema. El contexto sigue la política de Tree-sitter
del perfil, que omite el resaltado en archivos de más de 1 MiB.

Los marcadores de espacio, tabulación, espacio final y espacio duro son
visuales. En las ventanas de edición con el ajuste activo se muestran
en Normal y se ocultan en Insertar, Visual, Reemplazar y modo de
comandos. Al desactivar el ajuste con `Leader t w`, los marcadores
quedan ocultos en esa ventana aunque cambie de buffer. Alpha, Oil,
Telescope y los demás buffers especiales se muestran sin marcadores.
Las guías de indent-blankline siguen visibles.
