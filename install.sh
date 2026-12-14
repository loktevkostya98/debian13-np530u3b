#!/usr/bin/env bash
# Debian 13 (trixie) + KDE Plasma -> Samsung NP530U3B (Intel i3, 8GB, SATA SSD)
# Запуск: curl -fsSL https://raw.githubusercontent.com/loktevkostya98/REPO/main/install.sh | sudo bash
# Отключить части:  WITH_CHROME=0 WITH_VSCODE=0 WITH_FLATPAK_APPS=0 sudo -E bash install.sh

set -Eeuo pipefail

WITH_VSCODE="${WITH_VSCODE:-1}"
WITH_CHROME="${WITH_CHROME:-1}"
WITH_FLATPAK_APPS="${WITH_FLATPAK_APPS:-1}"

export DEBIAN_FRONTEND=noninteractive
APT="apt-get -y -o Dpkg::Options::=--force-confold"

log() { echo -e "\n\e[1;32m==> $*\e[0m"; }
warn() { echo -e "\e[1;33m[!] $*\e[0m"; }

[[ $EUID -eq 0 ]] || { echo "Запускай через sudo"; exit 1; }
. /etc/os-release
[[ "${VERSION_CODENAME:-}" == "trixie" ]] || warn "Это не Debian 13 (trixie), скрипт писался под него"

REAL_USER="${SUDO_USER:-}"

# ---------------------------------------------------------------- 1. APT
log "Включаю contrib / non-free / non-free-firmware"
if [[ -f /etc/apt/sources.list.d/debian.sources ]]; then
  sed -i -E '/^Components:/ { /non-free-firmware/! s/$/ non-free-firmware/; /contrib/! s/$/ contrib/; /(^| )non-free( |$)/! s/$/ non-free/ }' \
    /etc/apt/sources.list.d/debian.sources
elif [[ -f /etc/apt/sources.list ]]; then
  sed -i -E '/^deb /{ /non-free-firmware/! s/$/ contrib non-free non-free-firmware/ }' /etc/apt/sources.list
fi

log "Обновляю систему"
apt-get update
$APT full-upgrade

# ---------------------------------------------------------------- 2. Драйверы / прошивки
log "Микрокод и прошивки"
$APT install \
  intel-microcode firmware-linux firmware-linux-nonfree firmware-misc-nonfree \
  firmware-atheros firmware-iwlwifi firmware-brcm80211 firmware-realtek \
  bluez bluez-firmware pciutils usbutils lshw

# Wi-Fi: в NP530U3B бывает Atheros, Intel или Broadcom
if lspci -nn | grep -iE 'network|wireless' | grep -qi broadcom; then
  log "Найден Broadcom Wi-Fi -> broadcom-sta-dkms"
  $APT install linux-headers-amd64 broadcom-sta-dkms
fi

log "Графика Intel (HD Graphics) + аппаратное видео"
$APT install \
  mesa-utils mesa-vulkan-drivers libgl1-mesa-dri \
  i965-va-driver vainfo intel-gpu-tools

# ---------------------------------------------------------------- 3. Питание / охлаждение
log "TLP + thermald (батарея, нагрев)"
$APT purge power-profiles-daemon || true
$APT install tlp tlp-rdw thermald
systemctl enable --now tlp thermald
systemctl mask systemd-rfkill.service systemd-rfkill.socket || true

# ---------------------------------------------------------------- 4. SSD / память
log "TRIM, zram, swappiness"
systemctl enable --now fstrim.timer
$APT install zram-tools
cat > /etc/default/zramswap <<'EOF'
ALGO=zstd
PERCENT=30
PRIORITY=100
EOF
systemctl restart zramswap || true
echo 'vm.swappiness=10' > /etc/sysctl.d/99-swappiness.conf
echo 'vm.vfs_cache_pressure=50' >> /etc/sysctl.d/99-swappiness.conf
sysctl --system >/dev/null
# журнал не раздувать
mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nSystemMaxUse=200M\n' > /etc/systemd/journald.conf.d/size.conf

# ---------------------------------------------------------------- 5. Samsung-специфика
log "Samsung: модуль samsung-laptop (если подходит)"
if modprobe samsung-laptop 2>/dev/null && lsmod | grep -q samsung_laptop; then
  echo samsung-laptop > /etc/modules-load.d/samsung-laptop.conf
else
  warn "samsung-laptop не загрузился (при UEFI-загрузке это нормально)"
fi

# ---------------------------------------------------------------- 6. Софт из Debian
log "Базовый софт"
$APT install \
  git curl wget ca-certificates gnupg build-essential \
  htop btop fastfetch tree unzip p7zip-full unrar-free rsync \
  python3 python3-pip python3-venv pipx \
  vim nano tmux ripgrep fd-find jq \
  smartmontools lm-sensors nvme-cli hdparm \
  gparted timeshift \
  vlc ffmpeg \
  libreoffice libreoffice-kf6 libreoffice-l10n-ru hunspell-ru \
  kdeconnect krita okular gwenview ark kate \
  firefox-esr firefox-esr-l10n-ru \
  fonts-noto fonts-noto-color-emoji fonts-liberation2 fonts-firacode \
  ufw \
  usb-modeswitch
# mscorefonts качает установщик с SourceForge и спрашивает EULA. Не в общем списке:
# если SourceForge лежит, остальной софт всё равно ставится.
echo "ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true" | debconf-set-selections || true
apt-get install -y ttf-mscorefonts-installer || warn "mscorefonts не встали, это не критично"
sensors-detect --auto >/dev/null 2>&1 || true

# Firewall: закрыть входящие, открыть KDE Connect
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
ufw allow 1714:1764/tcp >/dev/null
ufw allow 1714:1764/udp >/dev/null
ufw --force enable >/dev/null

# ---------------------------------------------------------------- 7. Сторонние репозитории
install -d -m 0755 /etc/apt/keyrings

if [[ "$WITH_VSCODE" == "1" ]]; then
  log "Репозиторий VS Code"
  curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor --yes -o /etc/apt/keyrings/microsoft.gpg
  echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/microsoft.gpg] https://packages.microsoft.com/repos/code stable main" \
    > /etc/apt/sources.list.d/vscode.list
fi

if [[ "$WITH_CHROME" == "1" ]]; then
  log "Репозиторий Google Chrome"
  curl -fsSL https://dl.google.com/linux/linux_signing_key.pub | gpg --dearmor --yes -o /etc/apt/keyrings/google-chrome.gpg
  echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/google-chrome.gpg] https://dl.google.com/linux/chrome/deb/ stable main" \
    > /etc/apt/sources.list.d/google-chrome.list
fi

apt-get update
[[ "$WITH_VSCODE" == "1" ]] && $APT install code
[[ "$WITH_CHROME" == "1" ]] && $APT install google-chrome-stable
# чтобы Chrome/VS Code не плодили дубли репо при своём апдейте
rm -f /etc/apt/sources.list.d/google-chrome.sources 2>/dev/null || true

# ---------------------------------------------------------------- 8. Flatpak
log "Flatpak + Flathub"
$APT install flatpak plasma-discover-backend-flatpak
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

if [[ "$WITH_FLATPAK_APPS" == "1" ]]; then
  flatpak install -y --noninteractive flathub \
    org.telegram.desktop \
    com.github.tchx84.Flatseal || warn "Flatpak-приложения не поставились (проверь сеть)"
fi

# ---------------------------------------------------------------- 9. Финал
log "Обновляю initramfs / grub"
update-initramfs -u
update-grub || true

if [[ -n "$REAL_USER" ]]; then
  usermod -aG video,audio,plugdev,dialout "$REAL_USER" 2>/dev/null || true
fi

log "Готово. Перезагрузись: sudo reboot"
echo "Проверки после ребута:  vainfo | head ; sensors ; tlp-stat -s ; zramctl ; lsblk -D"
