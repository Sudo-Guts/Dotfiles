# N4 · Typst y operadores HDL

Core instala Typst CLI 0.15.1, Tinymist 0.15.14 y Websocat 1.14.2 con
artefactos Linux musl para x86_64 y aarch64. C4 verifica la arquitectura,
el tamaño y el SHA-256 de cada publicación antes de activar el binario.
Neovim usa las rutas gestionadas de Tinymist, Typst y Websocat.

Tinymist aporta el LSP y el formateador integrado Typstyle 0.15.2. Conform usa
Typstyle a través de LSP con sangría de dos espacios. Mason continúa
gestionando las herramientas declaradas en su inventario. Typst y Tinymist
usan los recibos C4. Lazy fija `typst-preview.nvim` v1.6.0 y Tree-sitter
instala el parser Typst en la revisión registrada por su plugin fijado.

| Atajo en un buffer Typst | Acción |
| --- | --- |
| `Leader t p` | Alternar la vista previa local en Zen |
| `Leader t b` | Guardar y compilar un PDF junto al documento |
| `Leader t s` | Detener la vista previa del documento |
| `Leader c f` | Formatear con Typstyle mediante Conform |
| `tyeq`, `tytable`, `tycode` | Snippets de LuaSnip para ecuación, tabla y bloque de código |

La vista previa escucha en `127.0.0.1` y usa un puerto dinámico. Abre un
documento `.typ` guardado antes de iniciar la vista previa. La compilación,
el LSP y la vista previa buscan `typst.toml` o `.git` para resolver las rutas
del proyecto y usan la carpeta del documento cuando falta un marcador.
Al compilar, Typst puede resolver dependencias que el documento declare
mediante `#import "@preview/…"`.

En Verilog y SystemVerilog los operadores se muestran como ASCII. El
portapapeles sigue el flujo de [N3](NEOVIM-N3.md).

`dotfiles doctor` verifica los artefactos C4 y el inventario de Neovim.
La matriz Arch del módulo usa los mismos binarios musl. La instalación
general en Arch sigue sujeta al requisito de GHDL descrito en
[la política de plataformas](../setup/PLATFORM.md).
