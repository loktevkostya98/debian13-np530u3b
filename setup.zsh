#!/usr/bin/env zsh
# Единая автоустановка Debian 13 (trixie) + KDE Plasma на Samsung NP530U3B.
# Питание, репозитории, темы, обои, терминал.
#
# Из zsh, из-под обычного пользователя (не root):
#   curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/setup.zsh -o /tmp/np530-setup.zsh && sudo zsh /tmp/np530-setup.zsh
#
# Лёгкий прогон (без Chrome, VS Code, Android, Steam, Docker):
#   curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/setup.zsh -o /tmp/np530-setup.zsh && sudo WITH_CHROME=0 WITH_VSCODE=0 WITH_ANDROID=0 WITH_GAMES=0 WITH_DOCKER=0 zsh /tmp/np530-setup.zsh
#
# Заряд до 100% вместо ~80%:  BATTERY_LIMIT=0

set -euo pipefail

REPO="https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  print -P "%F{red}Запускай через sudo, из сессии обычного пользователя:%f"
  print "  curl -fsSL $REPO/setup.zsh -o /tmp/np530-setup.zsh && sudo zsh /tmp/np530-setup.zsh"
  exit 1
fi

if [[ -z "${SUDO_USER:-}" || "$SUDO_USER" == "root" ]]; then
  print -P "%F{red}SUDO_USER пустой. Не заходи в root и не используй sudo -i.%f"
  print "Нужна команда sudo zsh из обычного пользователя, иначе темы, обои и zsh некому прописать."
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive

# Значения по умолчанию. Всё, что уже задано в окружении sudo, не затирается.
export BATTERY_LIMIT="${BATTERY_LIMIT:-1}"
export PCIE_ASPM_FORCE="${PCIE_ASPM_FORCE:-0}"
export BT_OFF="${BT_OFF:-0}"
export WITH_DRIVERS="${WITH_DRIVERS:-1}"
export WITH_POWER="${WITH_POWER:-1}"
export WITH_CHROME="${WITH_CHROME:-1}"
export WITH_VSCODE="${WITH_VSCODE:-1}"
export WITH_FLATPAK_APPS="${WITH_FLATPAK_APPS:-1}"
export WITH_FONT="${WITH_FONT:-1}"
export WITH_KDE_TWEAKS="${WITH_KDE_TWEAKS:-1}"
export WITH_SYSTEM_EXTRAS="${WITH_SYSTEM_EXTRAS:-1}"
export WITH_ANDROID="${WITH_ANDROID:-1}"
export WITH_DOCKER="${WITH_DOCKER:-1}"
export WITH_GAMES="${WITH_GAMES:-1}"
export WITH_BACKUPS="${WITH_BACKUPS:-1}"
export WITH_LEARN="${WITH_LEARN:-1}"
export WITH_LOOKS="${WITH_LOOKS:-1}"
export WAYDROID_GAPPS="${WAYDROID_GAPPS:-1}"

log() { print -P "\n%F{green}==> $* %f"; }

log "Базовые пакеты для установщика"
apt-get update
apt-get install -y bash curl ca-certificates gnupg

# mscorefonts спрашивает EULA, без этого apt может встать
echo "ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true" \
  | debconf-set-selections || true

if [[ ! -f /etc/apt/sources.list.d/debian-backports.sources && ! -f /etc/apt/sources.list.d/backports.list ]]; then
  log "Репозиторий trixie-backports (приоритет 100, само ничего не обновит)"
  if [[ -f /usr/share/keyrings/debian-archive-keyring.gpg ]]; then
    cat > /etc/apt/sources.list.d/debian-backports.sources <<'EOF'
Types: deb
URIs: https://deb.debian.org/debian
Suites: trixie-backports
Components: main contrib non-free non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
EOF
  fi
fi

run_step() {
  local name="$1"
  local url="$REPO/${name}.sh"
  log "########  ${name}.sh"
  local tmp
  tmp="$(mktemp)"
  curl -fsSL --retry 3 --retry-delay 2 -o "$tmp" "$url"
  # дочерние скрипты на bash; окружение (SUDO_USER, WITH_*, BATTERY_LIMIT) наследуется
  bash "$tmp"
  rm -f "$tmp"
}

for step in install power extras extras2; do
  run_step "$step"
done

print -P "\n%F{green}Готово.%f Перезагрузись, чтобы ядро подхватило питание и микрокод:"
print "  sudo reboot"
print ""
print "После входа:"
print "  np530-power          # governor, RC6, ASPM, износ батареи, ватты"
print "  Konsole -> профиль Plushki"
print "  Обои: ~/Pictures/Wallpapers"
print "  Заряд ограничен ~80% (BATTERY_LIMIT=1). Снять: sudo BATTERY_LIMIT=0 zsh /tmp/np530-setup.zsh"
print "    или только питание: curl -fsSL $REPO/power.sh | sudo BATTERY_LIMIT=0 bash"
