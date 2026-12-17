
# ============================================================
# Prompt — Catppuccin Mocha
# ============================================================

function dotfiles_precmd() {

    # --------------------------------------------------------
    # Color Palette
    # --------------------------------------------------------

    local mauve="#cba6f7"
    local blue="#89b4fa"
    local surface="#585b70"

    # --------------------------------------------------------
    # State
    # --------------------------------------------------------

    local ghost="󱙜"
    local label="$PWD"
    local width="${COLUMNS:-80}"

    # --------------------------------------------------------
    # Current Directory
    # --------------------------------------------------------

    if [[ "$PWD" == "$HOME" ]]; then
        ghost="󱙝"
        label="~"

    elif [[ "$PWD" == "$HOME/"* ]]; then
        label="~/${PWD#$HOME/}"
    fi


    # --------------------------------------------------------
    # Path Length
    # --------------------------------------------------------

    local maxpath=$(( width > 35 ? width - 30 : 10 ))

    if (( ${#label} > maxpath )); then
        label="…${label[-maxpath,-1]}"
    fi


    # --------------------------------------------------------
    # Escape Prompt Characters
    # --------------------------------------------------------

    # Evita interpretar '%' contenido en nombres de directorios.
    label=${label//\%/%%}

    local user_label=${USER//\%/%%}


    # --------------------------------------------------------
    # Prompt Width
    # --------------------------------------------------------

    local left="╭──[ $ghost ][ $label ]"
    local right="[ $user_label ]──╮"

    local pad=$(( width - ${#left} - ${#right} - 3 ))

    (( pad >= 0 )) || pad=0


    # --------------------------------------------------------
    # Prompt Composition
    # --------------------------------------------------------

    DF_PROMPT_TOP="%B%F{$mauve}╭──%f%b\
%F{$mauve}[ $ghost ]%f\
%F{$blue}[ $label ]%f \
%F{$surface}${(l:$pad::-:)}%f \
%F{$mauve}[ $user_label ]%f\
%F{$mauve}──╮%f"

    DF_PROMPT_BOTTOM="%B%F{$mauve}╰──%f%b\
%F{$mauve}➤  %f"


    # --------------------------------------------------------
    # Git Status
    # --------------------------------------------------------

    dotfiles_git_refresh

    return 0
}


# ============================================================
# Hooks
# ============================================================

autoload -Uz add-zsh-hook

# Evita duplicar el hook si ~/.zshrc se recarga.
add-zsh-hook -d precmd dotfiles_precmd 2>/dev/null
add-zsh-hook precmd dotfiles_precmd

typeset -U \
    precmd_functions \
    preexec_functions \
    chpwd_functions


# ============================================================
# Prompt
# ============================================================

PROMPT='${DF_PROMPT_TOP}
${DF_PROMPT_BOTTOM}'

RPROMPT='${DF_GIT_PROMPT}'
