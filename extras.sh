#!/usr/bin/env bash
# Плюшки для Debian 13 + KDE: терминал (zsh + starship + fzf + zoxide + Nerd Font),
# CLI-утилиты, git/tmux/vim конфиги, лёгкий тюнинг KDE под слабый ноут.
# Запуск: curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/extras.sh | sudo bash
# Отключить части: WITH_FONT=0 WITH_KDE_TWEAKS=0 WITH_SYSTEM_EXTRAS=0

set -Eeuo pipefail

WITH_FONT="${WITH_FONT:-1}"
WITH_KDE_TWEAKS="${WITH_KDE_TWEAKS:-1}"
WITH_SYSTEM_EXTRAS="${WITH_SYSTEM_EXTRAS:-1}"

export DEBIAN_FRONTEND=noninteractive

log() { echo -e "\n\e[1;32m==> $*\e[0m"; }
warn() { echo -e "\e[1;33m[!] $*\e[0m"; }

[[ $EUID -eq 0 ]] || { echo "Запускай через sudo"; exit 1; }

TARGET_USER="${SUDO_USER:-}"
if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then
  echo "Запускай через sudo из-под обычного пользователя, не из root-сессии"
  exit 1
fi
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
as_user() { runuser -u "$TARGET_USER" -- "$@"; }

# Ставит пакеты по одному: если какого-то нет в репо, остальные всё равно поставятся
try_install() {
  for p in "$@"; do
    apt-get install -y "$p" >/dev/null 2>&1 && echo "  + $p" || warn "пакет $p не поставился, пропускаю"
  done
}

# ---------------------------------------------------------------- 1. Пакеты
log "Терминал и CLI-утилиты"
apt-get update
try_install \
  zsh zsh-autosuggestions zsh-syntax-highlighting \
  starship fzf zoxide bat eza fd-find ripgrep \
  ncdu duf tldr \
  neovim tmux htop btop fastfetch \
  git-delta lazygit \
  trash-cli wl-clipboard xclip \
  curl wget unzip fontconfig

# Debian называет бинарники batcat / fdfind
[[ -x /usr/bin/batcat && ! -e /usr/local/bin/bat ]] && ln -s /usr/bin/batcat /usr/local/bin/bat
[[ -x /usr/bin/fdfind && ! -e /usr/local/bin/fd ]] && ln -s /usr/bin/fdfind /usr/local/bin/fd

# Если starship нет в репо Debian, ставим официальным установщиком
if ! command -v starship >/dev/null 2>&1; then
  warn "starship нет в apt, ставлю с официального сайта"
  curl -fsSL https://starship.rs/install.sh | sh -s -- -y || warn "starship не поставился"
fi

# ---------------------------------------------------------------- 2. Nerd Font
if [[ "$WITH_FONT" == "1" ]]; then
  log "Шрифт FiraCode Nerd Font (иконки для starship)"
  FONT_DIR="$TARGET_HOME/.local/share/fonts/FiraCodeNerd"
  if [[ ! -d "$FONT_DIR" ]]; then
    TMP="$(mktemp -d)"
    if curl -fsSL -o "$TMP/FiraCode.zip" \
         https://github.com/ryanoasis/nerd-fonts/releases/latest/download/FiraCode.zip; then
      mkdir -p "$FONT_DIR"
      unzip -qo "$TMP/FiraCode.zip" '*.ttf' -d "$FONT_DIR"
      chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.local"
      as_user fc-cache -f >/dev/null 2>&1 || true
    else
      warn "Не удалось скачать шрифт, пропускаю"
    fi
    rm -rf "$TMP"
  fi
fi

# ---------------------------------------------------------------- 3. zsh
log "Конфиг zsh"
ZSHRC="$TARGET_HOME/.zshrc"
[[ -f "$ZSHRC" && ! -f "$ZSHRC.bak-pre-extras" ]] && cp "$ZSHRC" "$ZSHRC.bak-pre-extras"

cat > "$ZSHRC" <<'EOF'
# ~/.zshrc  (сгенерирован extras.sh)

# --- история
HISTFILE=~/.zsh_history
HISTSIZE=50000
SAVEHIST=50000
setopt HIST_IGNORE_ALL_DUPS HIST_REDUCE_BLANKS SHARE_HISTORY INC_APPEND_HISTORY
setopt AUTO_CD INTERACTIVE_COMMENTS NO_BEEP

# --- автодополнение
autoload -Uz compinit && compinit -C
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"

# --- клавиши
bindkey -e
bindkey '^[[A' history-search-backward
bindkey '^[[B' history-search-forward
bindkey '^[[H' beginning-of-line
bindkey '^[[F' end-of-line
bindkey '^[[3~' delete-char
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word

# --- PATH
export PATH="$HOME/.local/bin:$PATH"
export EDITOR=nvim
export PAGER=less
command -v bat >/dev/null && export MANPAGER="sh -c 'col -bx | bat -l man -p'"

# --- fzf / zoxide / starship
command -v fzf >/dev/null && source <(fzf --zsh) 2>/dev/null
command -v zoxide >/dev/null && eval "$(zoxide init zsh)"
export FZF_DEFAULT_OPTS='--height 40% --layout=reverse --border'
command -v fd >/dev/null && export FZF_DEFAULT_COMMAND='fd --type f --hidden --exclude .git'

# --- алиасы
if command -v eza >/dev/null; then
  alias ls='eza --icons --group-directories-first'
  alias ll='eza -lah --icons --group-directories-first --git'
  alias lt='eza --tree --level=2 --icons'
else
  alias ll='ls -lah --color=auto'
fi
command -v bat >/dev/null && alias cat='bat -pp'
alias grep='grep --color=auto'
alias ..='cd ..'
alias ...='cd ../..'
alias df='duf'
alias top='btop'
alias v='nvim'
alias g='git'
alias gs='git status -sb'
alias gl='git log --oneline --graph --decorate -20'
alias gd='git diff'
alias gp='git pull'
alias lg='lazygit'
alias rm='trash-put'
alias please='sudo $(fc -ln -1)'
alias ports='ss -tulpn'
alias myip='curl -s ifconfig.me; echo'
alias upd='sudo apt update && sudo apt full-upgrade && flatpak update -y'
alias clean='sudo apt autoremove --purge -y && sudo apt clean'
alias temp='sensors'
alias ff='fastfetch'

# --- полезные функции
mkcd() { mkdir -p "$1" && cd "$1"; }
extract() {
  case "$1" in
    *.tar.bz2|*.tbz2) tar xjf "$1" ;;
    *.tar.gz|*.tgz)   tar xzf "$1" ;;
    *.tar.xz)         tar xJf "$1" ;;
    *.tar.zst)        tar --zstd -xf "$1" ;;
    *.tar)            tar xf "$1" ;;
    *.zip)            unzip "$1" ;;
    *.7z)             7z x "$1" ;;
    *.rar)            unrar x "$1" ;;
    *.gz)             gunzip "$1" ;;
    *.xz)             unxz "$1" ;;
    *) echo "не знаю как распаковать '$1'" ;;
  esac
}

# --- плагины (syntax-highlighting должен быть последним среди плагинов)
[[ -r /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]] && \
  source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
[[ -r /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] && \
  source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

# --- промпт
command -v starship >/dev/null && eval "$(starship init zsh)"

# --- приветствие
[[ -o interactive && -z "$TMUX" ]] && command -v fastfetch >/dev/null && fastfetch
EOF
chown "$TARGET_USER:$TARGET_USER" "$ZSHRC"

# Минимальный .zshenv, чтобы zsh не ругался на отсутствие конфига при первом входе
touch "$TARGET_HOME/.zshenv" && chown "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.zshenv"

# zsh как оболочка по умолчанию
if [[ "$(getent passwd "$TARGET_USER" | cut -d: -f7)" != "/usr/bin/zsh" && -x /usr/bin/zsh ]]; then
  chsh -s /usr/bin/zsh "$TARGET_USER"
fi

# ---------------------------------------------------------------- 4. starship
log "Конфиг starship"
mkdir -p "$TARGET_HOME/.config"
cat > "$TARGET_HOME/.config/starship.toml" <<'EOF'
add_newline = true
command_timeout = 800

format = """
$username$hostname$directory$git_branch$git_status$python$nodejs$rust$cmd_duration
$character"""

[character]
success_symbol = "[❯](bold green)"
error_symbol = "[❯](bold red)"

[directory]
truncation_length = 3
truncation_symbol = "…/"
style = "bold cyan"

[git_branch]
symbol = " "
style = "bold purple"

[git_status]
style = "bold yellow"

[cmd_duration]
min_time = 2000
format = "[ $duration](yellow) "

[username]
show_always = false
format = "[$user]($style)@"

[hostname]
ssh_only = true
format = "[$hostname]($style) "

[python]
symbol = " "
[nodejs]
symbol = " "
[rust]
symbol = " "
EOF
chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.config/starship.toml"

# ---------------------------------------------------------------- 5. git / tmux / nvim
log "Конфиги git, tmux, nvim"
GITCONF="$TARGET_HOME/.gitconfig.extras"
cat > "$GITCONF" <<'EOF'
[init]
  defaultBranch = main
[pull]
  rebase = true
[push]
  autoSetupRemote = true
[rebase]
  autoStash = true
[core]
  pager = delta
[interactive]
  diffFilter = delta --color-only
[delta]
  navigate = true
  line-numbers = true
[merge]
  conflictstyle = zdiff3
[alias]
  st = status -sb
  co = checkout
  br = branch
  lg = log --oneline --graph --decorate -20
  last = log -1 HEAD --stat
  undo = reset --soft HEAD~1
EOF
chown "$TARGET_USER:$TARGET_USER" "$GITCONF"
# подключаем через include, чтобы не затирать user.name / user.email
as_user git config --global --get-all include.path | grep -qx '~/.gitconfig.extras' || \
  as_user git config --global --add include.path '~/.gitconfig.extras'

cat > "$TARGET_HOME/.tmux.conf" <<'EOF'
set -g mouse on
set -g history-limit 50000
set -g base-index 1
setw -g pane-base-index 1
set -g renumber-windows on
set -sg escape-time 0
set -g default-terminal "tmux-256color"
set -ag terminal-overrides ",xterm-256color:RGB"
set -g status-style "bg=#1e1e2e,fg=#cdd6f4"
set -g status-left "#[bold] #S "
set -g status-right "%H:%M  %d.%m "
bind | split-window -h -c "#{pane_current_path}"
bind - split-window -v -c "#{pane_current_path}"
bind r source-file ~/.tmux.conf \; display "reloaded"
EOF
chown "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.tmux.conf"

mkdir -p "$TARGET_HOME/.config/nvim"
if [[ ! -f "$TARGET_HOME/.config/nvim/init.lua" ]]; then
  cat > "$TARGET_HOME/.config/nvim/init.lua" <<'EOF'
local o = vim.opt
o.number = true
o.relativenumber = true
o.mouse = "a"
o.ignorecase = true
o.smartcase = true
o.expandtab = true
o.shiftwidth = 2
o.tabstop = 2
o.termguicolors = true
o.clipboard = "unnamedplus"
o.undofile = true
o.updatetime = 250
vim.g.mapleader = " "
vim.keymap.set("n", "<leader>w", ":w<CR>")
vim.keymap.set("n", "<leader>q", ":q<CR>")
EOF
fi
chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.config/nvim"

# ---------------------------------------------------------------- 6. Konsole
log "Konsole: профиль с Nerd Font"
KONSOLE_DIR="$TARGET_HOME/.local/share/konsole"
mkdir -p "$KONSOLE_DIR"
cat > "$KONSOLE_DIR/Plushki.profile" <<'EOF'
[Appearance]
ColorScheme=Breeze
Font=FiraCode Nerd Font Mono,11,-1,5,50,0,0,0,0,0

[General]
Name=Plushki
Parent=FALLBACK/

[Scrolling]
HistoryMode=2
ScrollBarPosition=2

[Interaction Options]
CopyTextAsHTML=false
TrimLeadingSpacesInSelectedText=true
TrimTrailingSpacesInSelectedText=true
EOF
chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.local/share/konsole"
if command -v kwriteconfig6 >/dev/null; then
  as_user kwriteconfig6 --file konsolerc --group "Desktop Entry" --key DefaultProfile Plushki.profile || true
fi

# ---------------------------------------------------------------- 7. Тюнинг KDE
if [[ "$WITH_KDE_TWEAKS" == "1" ]] && command -v kwriteconfig6 >/dev/null; then
  log "Тюнинг KDE под слабый ноут"
  # индексатор файлов жрёт CPU и диск
  as_user balooctl6 disable >/dev/null 2>&1 || as_user balooctl disable >/dev/null 2>&1 || true
  # анимации быстрее
  as_user kwriteconfig6 --file kdeglobals --group KDE --key AnimationDurationFactor 0.5 || true
  # одиночный клик не нужен, но плавная прокрутка и композитор оставляем
  as_user kwriteconfig6 --file kwinrc --group Compositing --key LatencyPolicy Low || true
  # не писать статистику активностей
  as_user kwriteconfig6 --file kactivitymanagerdrc --group Plugins --key org.kde.ActivityManager.ResourceScoringEnabled false || true
fi

# ---------------------------------------------------------------- 8. Системные плюшки
if [[ "$WITH_SYSTEM_EXTRAS" == "1" ]]; then
  log "Системные плюшки: earlyoom, автообновление безопасности, лимиты"
  try_install earlyoom unattended-upgrades apt-listchanges needrestart smartmontools
  systemctl enable --now earlyoom >/dev/null 2>&1 || true

  # автоматические обновления безопасности
  cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF

  # быстрее закрываются зависшие службы при выключении
  mkdir -p /etc/systemd/system.conf.d
  printf '[Manager]\nDefaultTimeoutStopSec=10s\n' > /etc/systemd/system.conf.d/timeout.conf

  # SMART-мониторинг SSD
  systemctl enable --now smartmontools >/dev/null 2>&1 || systemctl enable --now smartd >/dev/null 2>&1 || true
fi

# ---------------------------------------------------------------- Финал
log "Готово. Закрой терминал и открой заново (или выйди и войди в сессию)"
echo "Шрифт в Konsole: Настройка -> Профили -> Plushki (FiraCode Nerd Font Mono)"
echo "Полезное: ll, lt, lg (lazygit), upd (обновить всё), extract файл, z папка (zoxide), Ctrl+R / Ctrl+T (fzf)"
