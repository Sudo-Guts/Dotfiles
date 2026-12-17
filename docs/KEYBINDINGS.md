# GUTS Keybindings Standard v0.1

El estándar usa Super en GNOME, Ctrl+Mayús en Kitty, el prefijo Ctrl+B en
Tmux y el Leader existente (Espacio) en Neovim. VS Code usa el acorde
Ctrl+Mayús+F12. Los atajos de GNOME se comprobaron con la distribución
Español (Latinoamérica), XKB `latam`. Las combinaciones numéricas usan la
fila superior. H/J/K/L corresponden a izquierda, abajo, arriba y derecha.

| Acción | GNOME y Forge | Kitty | Tmux (tras Ctrl+B) | Neovim (tras Leader) | VS Code (tras Ctrl+Mayús+F12) |
| --- | --- | --- | --- | --- | --- |
| Enfocar | Super+H/J/K/L | Ctrl+Mayús+H/J/K/L | h/j/k/l | h/j/k/l | h/j/k/l |
| Mover | Super+Mayús+H/J/K/L | Ctrl+Mayús+Alt+H/J/K/L | H/J/K/L | H/J/K/L | Mayús+H/J/K/L |
| Crear | Super+Enter, ventana Kitty | Ctrl+Mayús+Enter | Enter | Enter, vista del buffer | Enter, editor nuevo |
| Cerrar | Super+Delete física | Ctrl+Mayús+Supr | Supr, con confirmación | Supr, con confirmación si hay cambios pendientes | Supr, con aviso del editor si hay cambios pendientes |
| Dividir izquierda/derecha | Super+X | Ctrl+Mayús+X | x | x | x |
| Dividir arriba/abajo | Super+Y | Ctrl+Mayús+Y | y | y | y |
| Anterior/siguiente | Super+coma/punto, espacio | Ctrl+Mayús+coma/punto, pestaña | coma/punto, ventana | coma/punto, buffer | coma/punto, editor del grupo |
| Selección directa | Super+1–4, espacio | Ctrl+Mayús+1–9, pestaña | 1–9, ventana | Nativo | Nativo |
| Buscar | Super+F, escribir en la vista general | Ctrl+Mayús+F, luego `/` en el visor de scrollback | f, historial del panel | ff archivos, fg contenido, fb buffers, fh ayuda | Ctrl+F en editor y Ctrl+Mayús+F en proyecto, sin acorde |
| Redimensionar | Super+Ctrl+H/J/K/L; añadir Mayús para reducir por borde | Ctrl+Mayús+R, interfaz Kitty | r, luego hjkl; Esc para salir | w r, luego hjkl; Esc para salir | Comandos nativos |
| Maximizar/restaurar | Super+M | Nativo | z, ampliar panel | Nativo | Nativo |

En Forge, X fija la orientación izquierda/derecha y Y fija arriba/abajo
para la siguiente ventana que se incorpore al contenedor enfocado.
Kitty y Tmux abren un panel en esa dirección, mientras que Neovim y VS
Code abren otra vista del buffer o editor. El movimiento de una ventana
o panel existente usa las combinaciones H/J/K/L de la fila Mover. Super+Mayús+F
alterna flotante y mosaico. Para pantalla completa usa Super+Mayús+M.

## GNOME y Forge

Super+coma y Super+punto cambian al espacio contiguo, incluso si está
vacío. GNOME se detiene en los extremos de la fila DEV–EDA–DOC–MISC.
En esta Workstation, la tecla que el usuario llama Delete emite
`BackSpace` (XKB 22) y Supr emite `Delete` (XKB 119).
Super+Delete física usa `<Super>BackSpace` y solicita a Mutter el cierre
de la ventana enfocada. La aplicación puede pedir confirmación si hay
cambios pendientes. Super+Supr queda libre. En un cliente Wayland que haya inhibido los atajos globales,
Super+Alt+Escape permite recuperar los atajos de GNOME.

| Atajo | Acción |
| --- | --- |
| Super+Mayús+1–4 | Mover ventana a DEV, EDA, DOC o MISC |
| Super+Escape | Bloquear sesión |
| Super+T / B / C / E / A | Kitty / Zen Browser / ChatGPT / Archivos / aplicaciones |
| Super / Super+Tab | Vista general / selector de aplicaciones |
| Super+Alt+1–4 | Activar posición del Dock |
| Super+Alt+Mayús+1–4 | Abrir otra ventana en esa posición del Dock |
| Super+Alt+H / Super+Alt+Escape | Minimizar / restaurar atajos reservados por un cliente Wayland |
| Super+V | Notificaciones y calendario |

Super+T sustituye el antiguo Ctrl+T de Kitty y devuelve Ctrl+T a las
aplicaciones. Las capturas de pantalla y las alternativas Alt+F4 y Alt+F10
se conservan. Space Bar 34 recibe una corrección local para que preserve
los atajos nativos de mover ventanas al cargar.

## Atajos locales y cierre seguro

- Kitty conserva Ctrl+Mayús+C/V. El cierre de un panel pide confirmación
  cuando hay un programa activo distinto del shell. Ctrl+Mayús+Retroceso
  y Ctrl+Mayús+W usan la misma confirmación. Ctrl+Mayús+`[`/`]` cambia de
  panel en orden lineal. Ctrl+Mayús+Alt+B y Ctrl+Mayús+B conservan el
  movimiento secuencial. Las divisiones y la navegación espacial usan
  la disposición `splits`.
- Tmux conserva el selector de sesión en Ctrl+B, s. Ctrl+B seguido de
  Ctrl+R recarga, R renombra la ventana, F busca ventanas, Alt+S renombra
  la sesión y Alt+L vuelve a la ventana anterior. Ctrl+B seguido de X
  también solicita confirmación para cerrar un panel. Se conservan las
  entradas al modo de copia y sus comandos.
- En documentos Typst, `Leader t p` alterna la vista previa en Zen,
  `Leader t b` compila el PDF y `Leader t s` detiene la vista previa.
  [Typst en Neovim](NEOVIM-N4.md)
- Neovim copia al portapapeles del sistema con los yanks nativos.
  [Portapapeles y registros](NEOVIM-N3.md)
- Neovim conserva Oil, Telescope, LSP, depuración, flujos HDL, portapapeles
  y edición modal. Leader w s guarda, Leader w coma/punto cambia de vista,
  Leader f j / f J abre Flash, Leader g h agrupa Git y Leader d x agrupa
  diagnósticos de Trouble. Los atajos visuales mantienen su contexto.
- VS Code mantiene edición, búsqueda, guardado y portapapeles habituales.
  El acorde se aplica fuera del terminal integrado. La navegación se
  limita a editores abiertos dentro del grupo. Supr cierra el editor
  activo usando las comprobaciones de guardado del producto.

## Aplicación y reversión

```bash
~/.dotfiles/bin/dotfiles-desktop apply keybindings
~/.dotfiles/bin/dotfiles-desktop verify keybindings
~/.dotfiles/bin/dotfiles-desktop revert keybindings
```

La aplicación guarda los valores dconf y los archivos de usuario que
afecta. Si Kitty tiene una copia local de la configuración, agrega sólo
la inclusión del módulo. Si ya hay un archivo de atajos de VS Code, la
aplicación se detiene para conservarlo. La corrección de Space Bar se
carga en el siguiente inicio de sesión, tanto al aplicar como al
revertir. Kitty y Neovim vuelven a leer los módulos al abrirse y VS Code
carga los atajos de usuario. Para recuperar las asignaciones originales
de Tmux tras revertir, inicia un servidor nuevo cuando ya no necesites
las sesiones abiertas. Un servidor existente conserva sus tablas en
memoria.
