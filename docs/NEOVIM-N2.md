# N2 — Verible para Verilog y SystemVerilog

Neovim conserva un servidor Verible por proyecto y usa el filetype del
buffer para decidir qué diagnósticos mostrar. Los archivos `.vh` se
detectan como `verilog` y `.sv` y `.svh` siguen usando `systemverilog`.
Los archivos `.v` conservan la detección de Neovim porque la extensión
también se usa en otros lenguajes. En un archivo ambiguo se puede elegir
`:setlocal filetype=verilog`.

| Regla | Verilog (`.v`, `.vh`) | SystemVerilog (`.sv`, `.svh`) |
| --- | --- | --- |
| `always-comb` | Se omite la sugerencia de sustituir `always @*`, válido en Verilog, por `always_comb`, propio de SystemVerilog. | Se respeta el resultado de Verible y la configuración del proyecto. |
| `explicit-parameter-storage-type` | Se omite la advertencia. Un parámetro de Verilog puede tener tipo implícito y la regla imponía una convención ajena al perfil. | Se respeta el resultado de Verible y la configuración del proyecto. |
| `unpacked-dimensions-range-ordering` | Se omite la advertencia de estilo. El rango explícito `[0:N-1]` es válido y el tamaño abreviado `[N]` corresponde a SystemVerilog. | Se respeta el resultado de Verible y la configuración del proyecto. |

Verible `v0.0-4296-g0f262651` habilita estas tres reglas de forma
predeterminada. El conjunto instalado tiene 42 reglas activadas por defecto.
`verible-verilog-lint --help_rules=all` muestra el estado de cada regla.
`--rules` y `--rules_config` trabajan a nivel de proceso.
`--rules_config_search` permite buscar `.rules.verible_lint` en los
directorios ascendentes de cada archivo, por lo que un `.v` y un `.sv`
en el mismo directorio comparten las reglas. Se conserva esa búsqueda
y se aplican las tres exclusiones al recibir los avisos de Verilog en
Neovim. Los errores sintácticos, las otras reglas, la navegación y el
formateo siguen a cargo de Verible.

Esta versión entrega los diagnósticos por notificación y por consulta.
Neovim usa la consulta cuando está disponible para evitar listados
duplicados. Si se cambia el filetype de un buffer abierto, el perfil
nuevo se aplica cuando se actualizan sus diagnósticos. El filtro actúa únicamente en el cliente Verible de Neovim.
El binario sigue usando su parser de SystemVerilog para ambos lenguajes,
así que este perfil no certifica la conformidad con un estándar IEEE
de Verilog. Un encabezado abierto sin el módulo que lo incluye puede
carecer de contexto sintáctico.
