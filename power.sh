#!/usr/bin/env bash
# Управление питанием + драйверы чипсета/контроллеров для Samsung NP530U3B (Debian 13).
# Запуск: curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/power.sh | sudo bash
#
# Про драйверы: в Linux "драйверов чипсета" как в Windows нет, всё это модули ядра
# (SMBus, MEI, USB, SATA, картридер, звук и т.д.). Скрипт подгружает нужные модули,
# ставит прошивки и показывает устройства, для которых драйвера нет, или прошивку,
# которую ядро не нашло.
#
# Опции (по умолчанию выключены, включаются =1):
#   BATTERY_LIMIT=1     лимит заряда ~80% через samsung-laptop (если платформенный драйвер грузится)
#   PCIE_ASPM_FORCE=1   добавить pcie_aspm=force в GRUB (экономит больше, но на части BIOS вешает систему)
#   BT_OFF=1            выключать Bluetooth при старте системы
# Отключить части: WITH_DRIVERS=0 WITH_POWER=0

set -Eeuo pipefail

WITH_DRIVERS="${WITH_DRIVERS:-1}"
WITH_POWER="${WITH_POWER:-1}"
BATTERY_LIMIT="${BATTERY_LIMIT:-0}"
PCIE_ASPM_FORCE="${PCIE_ASPM_FORCE:-0}"
BT_OFF="${BT_OFF:-0}"

export DEBIAN_FRONTEND=noninteractive

log() { echo -e "\n\e[1;32m==> $*\e[0m"; }
warn() { echo -e "\e[1;33m[!] $*\e[0m"; }

[[ $EUID -eq 0 ]] || { echo "Запускай через sudo"; exit 1; }

try_install() {
  for p in "$@"; do
    apt-get install -y "$p" >/dev/null 2>&1 && echo "  + $p" || warn "пакет $p не поставился, пропускаю"
  done
}

apt-get update >/dev/null

# ================================================================ 0. Что за железо
log "Железо"
echo "CPU: $(lscpu | sed -n 's/^Model name:[[:space:]]*//p')"
echo "Ядро: $(uname -r)"
echo "Драйвер частоты: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver 2>/dev/null || echo нет)"
echo
lspci -nn

# ================================================================ 1. Драйверы чипсета и контроллеров
if [[ "$WITH_DRIVERS" == "1" ]]; then
  log "Прошивки и утилиты"
  try_install \
    intel-microcode firmware-linux firmware-misc-nonfree firmware-realtek \
    firmware-atheros firmware-iwlwifi firmware-brcm80211 \
    i2c-tools lm-sensors pciutils usbutils linux-cpupower

  log "Модули чипсета и контроллеров"
  # i2c-i801  - SMBus контроллер чипсета Intel
  # coretemp  - датчики температуры процессора
  # i2c-dev   - доступ к шинам I2C из userspace (sensors, i2cdetect)
  cat > /etc/modules-load.d/np530u3b.conf <<'EOF'
i2c-dev
i2c-i801
coretemp
EOF
  for m in i2c-dev i2c-i801 coretemp rtsx_pci rtsx_pci_sdmmc mei_me xhci_pci ehci_pci ahci snd_hda_intel uvcvideo btusb; do
    modprobe "$m" 2>/dev/null && echo "  + $m" || echo "  - $m (нет такого устройства или модуль не нужен)"
  done

  # Samsung platform driver: управление подсветкой и режимами, на UEFI часто не грузится
  if modprobe samsung-laptop 2>/dev/null && lsmod | grep -q samsung_laptop; then
    echo samsung-laptop > /etc/modules-load.d/samsung-laptop.conf
    echo "  + samsung-laptop"
  else
    warn "samsung-laptop не загрузился (при UEFI-загрузке это нормально)"
  fi

  sensors-detect --auto >/dev/null 2>&1 || true

  log "Проверка: устройства PCI без драйвера"
  NODRV="$(lspci -nnk | awk '/^[0-9a-f]{2}:/{ if (dev!="" && !drv) print dev; dev=$0; drv=0; next } /Kernel driver in use:/{drv=1} END{ if (dev!="" && !drv) print dev }')"
  if [[ -n "$NODRV" ]]; then
    warn "У этих устройств нет драйвера (пришли мне строки, разберу):"
    echo "$NODRV"
  else
    echo "Все PCI-устройства с драйверами."
  fi

  log "Проверка: прошивки, которые ядро не нашло"
  MISSFW="$(dmesg 2>/dev/null | grep -iE 'firmware.*(failed|not found)|Direct firmware load.*failed' | sort -u | tail -20 || true)"
  if [[ -n "$MISSFW" ]]; then
    warn "Ядро не нашло прошивки:"
    echo "$MISSFW"
  else
    echo "Недостающих прошивок в dmesg нет."
  fi
fi

# ================================================================ 2. Управление питанием
if [[ "$WITH_POWER" == "1" ]]; then
  log "Конфликтующие менеджеры питания"
  apt-get purge -y power-profiles-daemon laptop-mode-tools >/dev/null 2>&1 || true

  log "TLP + thermald + powertop"
  try_install tlp tlp-rdw thermald powertop

  # Выбор governor под драйвер частоты
  SCALING_DRV="$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver 2>/dev/null || echo none)"
  if [[ "$SCALING_DRV" == "intel_pstate" ]]; then
    GOV_AC=powersave   # для intel_pstate это динамический режим, не "минимальная частота"
    GOV_BAT=powersave
  else
    GOV_AC=schedutil
    GOV_BAT=schedutil
  fi

  log "Конфиг TLP (/etc/tlp.d/50-np530u3b.conf)"
  mkdir -p /etc/tlp.d
  cat > /etc/tlp.d/50-np530u3b.conf <<EOF
# Samsung NP530U3B, SATA SSD. Сгенерировано power.sh
TLP_ENABLE=1

# --- CPU
CPU_SCALING_GOVERNOR_ON_AC=$GOV_AC
CPU_SCALING_GOVERNOR_ON_BAT=$GOV_BAT
CPU_ENERGY_PERF_POLICY_ON_AC=balance_performance
CPU_ENERGY_PERF_POLICY_ON_BAT=balance_power
CPU_MAX_PERF_ON_AC=100
CPU_MAX_PERF_ON_BAT=80
CPU_BOOST_ON_AC=1
CPU_BOOST_ON_BAT=0

# --- SATA SSD: DIPM без агрессивного min_power (он на части SSD даёт зависания)
SATA_LINKPWR_ON_AC=max_performance
SATA_LINKPWR_ON_BAT=med_power_with_dipm

# --- PCIe, runtime PM, USB
PCIE_ASPM_ON_AC=default
PCIE_ASPM_ON_BAT=powersave
RUNTIME_PM_ON_AC=on
RUNTIME_PM_ON_BAT=auto
USB_AUTOSUSPEND=1

# --- Wi-Fi и звук
WIFI_PWR_ON_AC=off
WIFI_PWR_ON_BAT=on
SOUND_POWER_SAVE_ON_AC=0
SOUND_POWER_SAVE_ON_BAT=10
SOUND_POWER_SAVE_CONTROLLER=Y

# --- прочее
NMI_WATCHDOG=0
EOF
  if [[ "$BT_OFF" == "1" ]]; then
    echo 'DEVICES_TO_DISABLE_ON_STARTUP="bluetooth"' >> /etc/tlp.d/50-np530u3b.conf
  fi

  systemctl enable --now tlp thermald >/dev/null 2>&1 || true
  systemctl mask systemd-rfkill.service systemd-rfkill.socket >/dev/null 2>&1 || true
  tlp start >/dev/null 2>&1 || warn "tlp start вернул ошибку, смотри: sudo tlp-stat -c"

  log "sysctl: меньше пробуждений диска"
  cat > /etc/sysctl.d/98-laptop-power.conf <<'EOF'
vm.dirty_writeback_centisecs=1500
kernel.nmi_watchdog=0
EOF
  sysctl --system >/dev/null 2>&1 || true

  log "Крышка ноутбука"
  mkdir -p /etc/systemd/logind.conf.d
  cat > /etc/systemd/logind.conf.d/50-np530u3b.conf <<'EOF'
[Login]
HandleLidSwitch=suspend
HandleLidSwitchExternalPower=suspend
HandleLidSwitchDocked=ignore
EOF
  echo "Режимы сна ядра: $(cat /sys/power/mem_sleep 2>/dev/null || echo неизвестно)  (в [] активный, deep = полноценный сон S3)"
  if ! swapon --show=TYPE,NAME --noheadings 2>/dev/null | grep -qE '^(partition|file)'; then
    warn "Дискового swap нет (только zram), поэтому гибернация не заработает. Сон в память работает."
  fi

  # Лимит заряда
  if [[ "$BATTERY_LIMIT" == "1" ]]; then
    log "Лимит заряда батареи"
    if [[ -w /sys/devices/platform/samsung/battery_life_extender ]]; then
      echo 'w /sys/devices/platform/samsung/battery_life_extender - - - - 1' > /etc/tmpfiles.d/np530u3b-battery.conf
      systemd-tmpfiles --create /etc/tmpfiles.d/np530u3b-battery.conf || true
      echo "  + заряд ограничен (~80%)"
    else
      warn "battery_life_extender недоступен (samsung-laptop не загрузился), лимит не включён"
    fi
  fi

  # ASPM force в GRUB
  if [[ "$PCIE_ASPM_FORCE" == "1" ]]; then
    log "pcie_aspm=force в GRUB"
    if ! grep -q 'pcie_aspm=force' /etc/default/grub; then
      cp -n /etc/default/grub /etc/default/grub.bak-np530u3b
      sed -i -E 's/^(GRUB_CMDLINE_LINUX_DEFAULT=")/\1pcie_aspm=force /' /etc/default/grub
      update-grub >/dev/null 2>&1 || warn "update-grub не отработал"
      warn "Если после ребута система не грузится: в GRUB нажми e, удали pcie_aspm=force, загрузись и верни /etc/default/grub.bak-np530u3b"
    fi
  fi

  # Хелпер для проверки
  cat > /usr/local/bin/np530-power <<'EOF'
#!/usr/bin/env bash
# Быстрая проверка настроек питания
echo "== CPU =="
echo "драйвер:  $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver 2>/dev/null)"
echo "governor: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)"
echo "частота:  $(awk '{printf "%d МГц", $1/1000}' /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null)"
echo; echo "== SATA link power =="
cat /sys/class/scsi_host/host*/link_power_management_policy 2>/dev/null | sort | uniq -c
echo; echo "== PCIe ASPM =="
cat /sys/module/pcie_aspm/parameters/policy 2>/dev/null
echo; echo "== Графика RC6 (должно расти, когда ноут простаивает) =="
cat /sys/class/drm/card0/power/rc6_residency_ms 2>/dev/null || echo "нет данных"
echo; echo "== Батарея =="
for b in /sys/class/power_supply/BAT*; do
  [[ -d "$b" ]] || continue
  echo "$(basename "$b"): $(cat "$b/status") $(cat "$b/capacity")%"
  [[ -r "$b/power_now" ]] && awk '{printf "потребление: %.1f Вт\n", $1/1000000}' "$b/power_now"
  if [[ -r "$b/energy_full" && -r "$b/energy_full_design" ]]; then
    awk -v f="$(cat "$b/energy_full")" -v d="$(cat "$b/energy_full_design")" 'BEGIN{printf "износ: ёмкость %.0f%% от заводской\n", f/d*100}'
  fi
done
echo; echo "== Температуры =="
sensors 2>/dev/null | grep -E 'Core|temp1|Package' || echo "sensors не настроен"
echo; echo "Подробно: sudo tlp-stat -s -c -p -b   |   что жрёт энергию: sudo powertop"
EOF
  chmod +x /usr/local/bin/np530-power
fi

# ================================================================ Финал
log "Готово. Желательно перезагрузиться: sudo reboot"
echo "После ребута: np530-power  (покажет governor, SATA, ASPM, RC6, износ батареи и потребление)"
echo "Замер на батарее без нагрузки: у нормального NP530U3B должно быть около 6-9 Вт при тусклом экране"
