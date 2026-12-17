# ============================================================
# Aliases
# ============================================================

# ------------------------------------------------------------
# Change Directory
# ------------------------------------------------------------

alias pj='cd ~/Projects'
alias vlsi='cd ~/Projects/VLSI'

# ------------------------------------------------------------
# Configuration
# ------------------------------------------------------------

alias Zsh='nvim ~/.zshrc'
alias Kitty='nvim ~/.config/kitty/kitty.conf'
alias Neovim='cd ~/.config/nvim'
alias Dotfiles='cd "$DOTFILES"'
alias Keys='nv $DOTFILES/config/zsh/aliases.zsh'

# ------------------------------------------------------------
# General
# ------------------------------------------------------------

alias cls='clear'
alias nv='nvim'

alias ll='ls -lah'
alias la='ls -A'
alias l='ls -CF'

# ============================================================
# Git
# ============================================================

alias g='git'

# ------------------------------------------------------------
# Status
# ------------------------------------------------------------

alias gs='git status'
alias gss='git status --short'
alias gsb='git status --short --branch'

# ------------------------------------------------------------
# Add
# ------------------------------------------------------------

alias ga='git add'
alias gaa='git add --all'

# ------------------------------------------------------------
# Commit
# ------------------------------------------------------------

alias gc='git commit'
alias gcm='git commit -m'
alias gca='git commit --amend'

# ------------------------------------------------------------
# Push / Pull
# ------------------------------------------------------------

alias gp='gpush'
alias gpf='git push --force-with-lease'
alias gpl='git pull'
alias gpr='git pull --rebase'

# ------------------------------------------------------------
# Fetch
# ------------------------------------------------------------

alias gf='git fetch'
alias gfa='git fetch --all --prune'

# ------------------------------------------------------------
# Branch
# ------------------------------------------------------------

alias gb='git branch'
alias gba='git branch --all'
alias gbd='git branch -d'
alias gbD='git branch -D'

# ------------------------------------------------------------
# Switch / Checkout
# ------------------------------------------------------------

alias gco='git checkout'
alias gsw='git switch'
alias gswc='git switch -c'

# ------------------------------------------------------------
# Restore
# ------------------------------------------------------------

alias gr='git restore'
alias grs='git restore --staged'

# ------------------------------------------------------------
# Diff
# ------------------------------------------------------------

alias gd='git diff'
alias gds='git diff --staged'

# ------------------------------------------------------------
# Stash
# ------------------------------------------------------------

alias gst='git stash'
alias gstp='git stash pop'
alias gstl='git stash list'
alias gsta='git stash apply'

# ------------------------------------------------------------
# Log
# ------------------------------------------------------------

alias gl='git log --oneline --decorate --graph'
alias gla='git log --oneline --decorate --graph --all'

alias glg='git log --graph --pretty=format:"%C(auto)%h%Creset %C(magenta)%d%Creset %s %C(blue)<%an>%Creset %C(green)(%cr)%Creset" --all'

# ============================================================
# GitHub CLI
# ============================================================


    alias ghme='gh auth status'

    # Repository
    alias ghr='gh repo view'
    alias ghrw='gh repo view --web'

    # Issues
    alias ghi='gh issue list'
    alias ghiv='gh issue view'

    # Pull Requests
    alias ghp='gh pr list'
    alias ghpv='gh pr view'
    alias ghpc='gh pr create'
    alias ghpm='gh pr merge'
    alias ghpco='gh pr checkout'


# Selección y diagnóstico
alias gpick='dotfiles_git_pick_branch'
alias glpick='dotfiles_git_pick_commit'
alias ghpick='dotfiles_gh_pick_repo'
alias dfcheck='bash "$DOTFILES/bin/doctor.sh"'
