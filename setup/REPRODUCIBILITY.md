# C5: reproducibilidad de Zsh y herramientas del editor

## Zsh

`setup/zsh-revisions.conf` es la fuente de las cuatro revisiones. Consulta
de referencias oficiales: 2026-11-29. No se cambia la version de Zsh de
la distribucion ni la configuracion de Neovim.

| Proyecto | Referencia consultada | Commit |
| --- | --- | --- |
| [Oh My Zsh](https://github.com/ohmyzsh/ohmyzsh) | master (revision consultada) | f8277e5043302a15094bedffcaca48e497fbcbac |
| [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions/tree/v0.7.1) | v0.7.1 | e52ee8ca55bcc56a17c828767a3f98f22a68d4eb |
| [zsh-history-substring-search](https://github.com/zsh-users/zsh-history-substring-search/tree/v1.1.0) | v1.1.0 | 400e58a87f72ecec14f783fbd29bc6be4ff1641c |
| [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting/tree/0.8.0) | 0.8.0 (tag anotado, commit resuelto) | db085e4661f6aafd24e5acb5b2e17e4dd5dddf3e |

Los nuevos repositorios se preparan en un temporal hermano, mediante fetch
del SHA y checkout detached de ese SHA. Se verifica antes de publicar sin
sobrescritura. Una instalacion existente con origin HTTPS oficial y arbol
limpio puede avanzar al pin si su HEAD es ancestro; un clon superficial
puede requerir --unshallow para demostrarlo. Se hace checkout detached sin
retroceder ni reescribir su rama. No se usa pull mutable, reset, clean, ni
checkout forzado; se rechazan cambios locales y repositorios ajenos. Los
archivos ignorados se conservan y Git no puede sobreescribirlos al cambiar
de revision. La verificacion de SHA Git identifica contenido exacto, no
implica firma criptografica de autor ni compilacion reproducible del shell.

Se respetan ZSH y ZSH_CUSTOM efectivos absolutos dentro de HOME/XDG
declarados. Las ubicaciones ajenas, simbolicas inesperadas, parciales y
superpuestas se rechazan. Plan consulta origen y revision sin fetch ni
refrescar el indice. Doctor exige pin exacto. Una copia historica que este
adelantada o divergente se conserva y requiere resolver manualmente antes
de aplicar, aunque el origin sea correcto. La instalacion no intenta ser
una transaccion conjunta de los cuatro repositorios. El cambio de shell
predeterminado conserva su contrato explicito. La configuracion Zsh ya
deshabilita actualizaciones automaticas de OMZ.

## Mason: lo fijado y lo que no queda fijado

El plugin mason.nvim conserva el commit `2a6940af80375532e5e9e7c1f2fc6319a1b7a69d`
(2.3.1). El catalogo de herramientas de config/nvim y lazy-lock.json siguen
intactos. La preparacion explicita solicita cada version prevista solo si
falta una herramienta o si update detecta desviacion segun el recibo. No se
descargan herramientas al abrir Neovim; una externa compatible por el
contrato existente no se duplica en Mason. Esto no verifica todos los
binarios de un proveedor externo.

Se descargo y verifico la [release del registro observada](https://github.com/mason-org/mason-registry/releases/tag/2026-11-29-worst-zephyr),
solo como evidencia. SHA-256 del registry.json.zip:
`150146ffe57905839ca92890407b98555c99bfd6b0d1ee3c22151aea88e9e317`.
SHA-256 del JSON: `805c49e30741e215913ee4b3d8c7c2a858f19b5131e4571155802e56449f2e89`.
Ambos coinciden con checksums.txt; el ZIP coincide con el digest oficial.
La foto tiene 608 recetas; **en C5 no era un lock del registro en ejecución; D2 fija esta misma foto**.

| Receta | Objetivo intacto | Version por defecto observada | Fuente y limite |
| --- | --- | --- | --- |
| lua-language-server | 3.19.1 | 3.19.2 | GitHub, artefacto por arquitectura; receta mutable |
| stylua | v2.5.2 | v2.6.0 | GitHub, plataforma GNU/musl |
| shfmt | v3.14.1 | v3.14.1 | GitHub, ejecutable por arquitectura |
| verible | v0.0-4296-g0f262651 | v0.0-4302-gc6b29d62 | GitHub, archivo static Linux |
| rust_hdl | v0.88.0 | v0.88.0 | GitHub, Linux x64 musl en receta |
| vhdl-style-guide | 3.35.0 | 3.36.0 | PyPI, Python >=3.8 y PyYAML >=5.1 sin lock transitivo |
| codelldb | v1.12.3 | v1.12.3 | GitHub VSIX, dependencias incluidas y ABI/ptrace pendientes |
| pyright | 1.1.414 | 1.1.414 | npm, Node >=14; fsevents ~2.3.3 opcional (macOS), resolucion npm no fijada en Dotfiles |
| ruff | 0.16.10 | 0.17.6 | GitHub, artefacto por plataforma |
| debugpy | 1.8.22 | 1.8.22 | PyPI, Python >=3.10, sin dependencias runtime declaradas; eleccion de rueda/entorno pip mutable |

Consultas de metadata: [Pyright](https://registry.npmjs.org/pyright/1.1.414),
[VSG](https://pypi.org/pypi/vsg/3.35.0/json), [debugpy](https://pypi.org/pypi/debugpy/1.8.22/json).
Los purl del registro y los targets no incluyen hashes de todos los
artefactos ni un lock de todas las ruedas/dependencias. D2 fija la release
anterior en Mason 2.3.1 y bloquea la preparación explícita de herramientas
si el JSON local no coincide con SHA-256
`805c49e30741e215913ee4b3d8c7c2a858f19b5131e4571155802e56449f2e89`.
No se refresca automáticamente al abrir el editor o el panel Mason.
Core Installation Release corrige el primer arranque: la preparación
explícita usa `registry.update` solo si faltan ambos archivos del registro,
ya que `registry.refresh` está deliberadamente desactivado. Reutiliza
un registro local con etiqueta y SHA-256 correctos. Si existe un registro
incompleto o distinto, falla sin sustituirlo.
Los paquetes del sistema siguen a cargo de Dotfiles, no de Mason.
Se conservan los targets históricos; resolver versiones antiguas todavía
depende de los proveedores y de las recetas específicas (incluyendo
dependencias npm/PyPI). Si el cache fijado se alteró, la preparación falla
sin instalar; no se borra automáticamente el cache. El inventario permite
diagnosticar el problema. No se certifica aún una instalación integral.

## Inventario local

Al preparar explicitamente Neovim se registra un TSV determinista en
`${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/mason.inventory.tsv`, modo
0600, bajo el bloqueo de C3. Se conserva si el contenido es igual y se
publica via temporal si cambia; se rechaza un destino ajeno. Es un
inventario de estado, no un mecanismo paralelo de respaldos ni una lista
que sustituya el catalogo de herramientas. Plan solo indica su existencia.
Doctor informa datos locales sin refrescar el registro; el inventario
persistente del ultimo intento explicito distingue:

- tag y SHA-256 del JSON local del registro oficial cuando existe;
- herramienta, ejecutable, objetivo, version del recibo, origen PURL y
  registro que figura en el recibo;
- proveedor externo, ausente, recibo ausente, coincidencia o desviacion;
- version CLI observada mediante --version con limite de dos segundos
  para LuaLS, StyLua, shfmt, Ruff y VSG gestionados, cuando responden;
  desviacion observada se registra separadamente. Los servidores y
  adaptadores que no tienen una consulta CLI no interactiva aprobada no
  se arrancan para inferir su version. Un dato ausente no se inventa.

No se escribe identidad, credenciales ni opciones de autenticacion.
El inventario es evidencia local, no certifica hash o funcionamiento de
cada binario ni cambia la politica de reconciliacion del editor. La
prueba integral de todos los proveedores y el lock de assets y
dependencias Python/npm quedan pendientes. No se declara reproducibilidad completa.
