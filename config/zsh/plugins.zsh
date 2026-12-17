
# ============================================================
# Oh My Zsh
# ============================================================

ZSH_THEME=""

# Deshabilitar actualización automática.
zstyle ':omz:update' mode disabled

# Nuestro prompt administra Git por su cuenta.
zstyle ':omz:alpha:lib:git' async-prompt no

ENABLE_CORRECTION="true"


# ============================================================
# Plugins
# ============================================================

plugins=()

for plugin in \
    git \
    zsh-interactive-cd \
    zsh-autosuggestions \
    zsh-history-substring-search
do
    plugin_dir="${ZSH_CUSTOM:-$ZSH/custom}/plugins/$plugin"
    builtin_plugin_dir="$ZSH/plugins/$plugin"

    if [[ -f "$plugin_dir/$plugin.plugin.zsh" ]] ||
       [[ -f "$builtin_plugin_dir/$plugin.plugin.zsh" ]]; then
        plugins+=("$plugin")
    fi
done

unset plugin_dir builtin_plugin_dir


# ============================================================
# Autosuggestions — Catppuccin Mocha
# ============================================================

# Overlay 1: sugerencias del historial.
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=#7f849c"


# ============================================================
# Syntax Highlighting — Catppuccin Mocha
# ============================================================

typeset -gA ZSH_HIGHLIGHT_STYLES

# Texto y errores.
ZSH_HIGHLIGHT_STYLES[default]='fg=#cdd6f4'
ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=#f38ba8'

# Comandos.
ZSH_HIGHLIGHT_STYLES[command]='fg=#a6e3a1'
ZSH_HIGHLIGHT_STYLES[builtin]='fg=#a6e3a1'
ZSH_HIGHLIGHT_STYLES[function]='fg=#a6e3a1'
ZSH_HIGHLIGHT_STYLES[alias]='fg=#a6e3a1'
ZSH_HIGHLIGHT_STYLES[hashed-command]='fg=#a6e3a1'
ZSH_HIGHLIGHT_STYLES[precommand]='fg=#a6e3a1'

# Palabras reservadas.
ZSH_HIGHLIGHT_STYLES[reserved-word]='fg=#cba6f7'

# Directorios y rutas.
ZSH_HIGHLIGHT_STYLES[path]='fg=#89b4fa,underline'
ZSH_HIGHLIGHT_STYLES[path_prefix]='fg=#89b4fa'

# Opciones de comandos.
ZSH_HIGHLIGHT_STYLES[single-hyphen-option]='fg=#94e2d5'
ZSH_HIGHLIGHT_STYLES[double-hyphen-option]='fg=#94e2d5'

# Cadenas.
ZSH_HIGHLIGHT_STYLES[single-quoted-argument]='fg=#f9e2af'
ZSH_HIGHLIGHT_STYLES[double-quoted-argument]='fg=#f9e2af'
ZSH_HIGHLIGHT_STYLES[dollar-quoted-argument]='fg=#f9e2af'

# Variables y expansiones.
ZSH_HIGHLIGHT_STYLES[assign]='fg=#fab387'
ZSH_HIGHLIGHT_STYLES[dollar-double-quoted-argument]='fg=#fab387'
ZSH_HIGHLIGHT_STYLES[history-expansion]='fg=#fab387'

# Operadores y separadores.
ZSH_HIGHLIGHT_STYLES[commandseparator]='fg=#cba6f7'
ZSH_HIGHLIGHT_STYLES[redirection]='fg=#cba6f7'
ZSH_HIGHLIGHT_STYLES[globbing]='fg=#f5c2e7'

# Comentarios.
ZSH_HIGHLIGHT_STYLES[comment]='fg=#7f849c'


# ============================================================
# Load Oh My Zsh
# ============================================================

if [[ -r "$ZSH/oh-my-zsh.sh" ]]; then

    # Evita cargar Oh My Zsh dos veces al ejecutar:
    #
    #   source ~/.zshrc
    #
    if [[ -z "${_GUTS_OMZ_LOADED:-}" ]]; then
        source "$ZSH/oh-my-zsh.sh"
        typeset -g _GUTS_OMZ_LOADED=1
    fi

else

    # Fallback mínimo si Oh My Zsh no está disponible.
    autoload -Uz compinit
    compinit -d "${HISTFILE:h}/zcompdump"

fi


# ============================================================
# Remove Conflicting Oh My Zsh Aliases
# ============================================================

# Algunas funciones propias utilizan nombres que Oh My Zsh
# también puede registrar como aliases.
#
# Se eliminan antes de cargar las funciones propias para evitar expansión
# accidental durante la definición de funciones.

for name in \
    gac \
    gacp \
    gnew \
    gdel \
    groot \
    gsync \
    ginfo \
    gcleanmerged \
    ghrepo \
    ghbranch \
    ghpr \
    ghprc \
    ghinfo \
    ise \
    digilent
do
    (( $+aliases[$name] )) && unalias "$name"
done

unset plugin name
