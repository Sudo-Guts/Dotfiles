# D2 — Development Environment

> Registro histórico. La plataforma vigente y los pasos de instalación se
> describen en [PLATFORM.md](PLATFORM.md).

Core incluye Tmux y Btop vía paquetes nativos; Fastfetch 2.72.0,
VS Code 1.148.0 (commit 661626d0e72f97806550790a98fb87116c9db825)
y Zen 1.24.3b vía el catálogo de artefactos. No se agregan repositorios
APT, PPA, AUR, Snap ni Flatpak. Noble/Trixie resuelven las bibliotecas
GTK/ALSA t64; Bookworm conserva sus nombres y su bloqueo Tree-sitter.
Arch conserva el bloqueo GHDL. Todas las rutas se derivan de HOME/XDG.

| Proveedor | Fuente de integridad |
| --- | --- |
| Code | [API Microsoft x64](https://update.code.visualstudio.com/api/update/linux-x64/stable/latest), [arm64](https://update.code.visualstudio.com/api/update/linux-arm64/stable/latest); datos observados el 29 nov 2026, URL inmutable por commit y hash en artifacts.conf. |
| Zen | [release 1.24.3b](https://github.com/zen-browser/desktop/releases/tag/1.24.3b), SHA-256 por asset (API oficial). El catálogo representa el sufijo b como -b para comparar versiones. |
| Fastfetch | [release 2.72.0](https://github.com/fastfetch-cli/fastfetch/releases/tag/2.72.0), SHA-256 del tar estándar por arquitectura. |
| Oil | [v2.16.0](https://github.com/stevearc/oil.nvim/releases/tag/v2.16.0), commit 17c0a8faaf48298a0c0cfb0d757c0eaee4ff7a32. |

Se comprobó en Debian 13 x86_64 la descarga, SHA-256, extracción acotada,
versión, activación C3/C4 con rutas con espacios y repetición sin descarga
de los tres artefactos. Oil abrió un directorio con Neovim 0.12.5 real;
se verificaron los bytes del registro Mason fijado y las opciones del
plugin Mason 2.3.1 real. En el rootfs Noble se
consultaron candidatos APT y ejecutaron tmux -V y btop --version desde
paquetes extraídos; el servidor Tmux no abrió el socket en ese aislamiento. ARM64 sólo catalogado (en Code tamaño
obtenido del servidor); no certificación GUI, ABI integral ni sandbox
gráfico en Noble. No se cambian las versiones C4/C5.

- Tmux: paleta Mocha sin plugins externos ni fuentes propias; hereda la
  fuente Iosevka de Kitty. Prefijo predeterminado Ctrl-b, división con
  prefijo + | o -, mouse y barra de estado.
- Btop: tema Mocha instalado en XDG_CONFIG_HOME/btop/themes; selecciona
  mocha en Options para no reescribir el archivo btop.conf que la app
  genera y modifica. Se proporciona btop.conf.example como referencia.
- Fastfetch usa colores ANSI de Mocha de Kitty e imprime información
  al solicitar el comando, no en cada inicio de shell.
- VS Code: ajustes gestionados por C3 en Code/User/settings.json; la
  configuración personalizada anterior queda respaldada. Paleta Mocha,
  Iosevka Nerd Font, dos espacios y detección de sangría. No se descarga
  automáticamente una extensión de tema. Editar los ajustes globales
  desde Code puede modificar o reemplazar el enlace: revisa git status
  y dotfiles backups/restore antes de reconciliar. Usa ajustes de
  proyecto cuando corresponda. No se toca extensiones ni otros perfiles.
- Zen: navegador y lanzador, no cookies, historial, extensiones ni
  perfil preexistente. La personalización gráfica del perfil es
  explícita: elige el color Mocha (#1e1e2e; acento #cba6f7) por espacio
  en Zen. No se fuerzan preferencias del usuario. Mantener actualizado
  el catálogo; no usar un navegador desactualizado.
- Neovim: Oil sustituye a Neo-tree; Espacio e abre el directorio del
  buffer, Espacio E abre flotante. Se confirma toda edición del sistema
  de archivos. No se borra el checkout antiguo de Neo-tree.
- Sangría: dos espacios en opciones generales y respaldos clang-format,
  StyLua, VSG, Verible y shfmt; config del proyecto tiene prioridad.
  Python/Ruff conserva cuatro espacios (PEP 8), Make y Go tabs.
  Verilog/SV conserva formato explícito. No se modifica RTL existente.
- Mason: etiqueta de registro fijada, verificación SHA-256 antes de
  instalar paquetes; no hay lock de dependencias transitivas completo.
  En Core Installation Release la primera preparación explícita obtiene el
  registro fijado sin activar la actualización implícita. Si ya existe un
  cache inválido, se conserva y se informa el error. Se deshabilita solo
  la optimización vim.loader de Lazy: Neovim 0.12.5 podía superar NAME_MAX
  al codificar rutas absolutas largas de los payloads C4.

C3 protege los destinos nuevos de los archivos configurados; C4 protege
sus binarios/lanzadores. No elimina datos anteriores ni configura GNOME.
Ver [propiedad y recuperación](RECOVERY.md) y [artefactos](ARTIFACTS.md).

Regresiones ejecutadas en D2: plataforma (35), APT (26), Pacman (31),
instalación/update simulados (18), recuperación (15), artefactos (12),
Zsh (5) y Neovim real sin plugins completos (10): 151 pasaron, una omitida
por ausencia de clang-format. También pasaron CLI, estado, GNOME, enlaces,
pruebas Lua de Mason y sintaxis Bash/Lua. ShellCheck de Noble advierte
SC2120 en dos funciones preexistentes; excluyendo ese aviso y SC1091
(el análisis habitual del proyecto), el análisis restante no reportó avisos.
