#!/usr/bin/env bash
# Управление питанием + драйверы чипсета для Samsung NP530U3B (Ivy Bridge, HD 4000, Debian 13).
# Запуск: curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/power.sh | sudo bash
#
# Опции:
#   BATTERY_LIMIT=1     лимит заряда ~80% (battery life extender / charge_types=Long Life). По умолчанию 0,
#                       setup.zsh включает 1.
#   PCIE_ASPM_FORCE=1   pcie_aspm=force в GRUB. Экономит больше, на части BIOS вешает загрузку.
#   BT_OFF=1            гасить Bluetooth при старте.
#   WITH_DRIVERS=0 / WITH_POWER=0  отключить соответствующую часть.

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

add_grub_param() {
  local p="$1"
  grep -qF "$p" /etc/default/grub && return 0
  if grep -q '^GRUB_CMDLINE_LINUX_DEFAULT="' /etc/default/grub; then
    sed -i "s/^GRUB_CMDLINE_LINUX_DEFAULT=\"/GRUB_CMDLINE_LINUX_DEFAULT=\"$p /" /etc/default/grub
  elif grep -q "^GRUB_CMDLINE_LINUX_DEFAULT='" /etc/default/grub; then
    sed -i "s/^GRUB_CMDLINE_LINUX_DEFAULT='/GRUB_CMDLINE_LINUX_DEFAULT='$p /" /etc/default/grub
  else
    echo "GRUB_CMDLINE_LINUX_DEFAULT=\"quiet $p\"" >> /etc/default/grub
  fi
  echo "  + grub: $p"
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
  cat > /etc/modules-load.d/np530u3b.conf <<'EOF'
i2c-dev
i2c-i801
coretemp
EOF
  for m in i2c-dev i2c-i801 coretemp rtsx_pci rtsx_pci_sdmmc mei_me xhci_pci ehci_pci ahci snd_hda_intel uvcvideo btusb; do
    modprobe "$m" 2>/dev/null && echo "  + $m" || echo "  - $m (нет такого устройства или модуль не нужен)"
  done

  # samsung_laptop: подсветка, лимит заряда, performance_level.
  # На части BIOS DMI не совпадает, тогда force=1. На чужом ноуте force не включать.
  if modprobe samsung_laptop 2>/dev/null && lsmod | grep -q '^samsung_laptop'; then
    echo samsung_laptop > /etc/modules-load.d/samsung-laptop.conf
    echo "  + samsung_laptop"
  elif modprobe samsung_laptop force=1 2>/dev/null && lsmod | grep -q '^samsung_laptop'; then
    echo samsung_laptop > /etc/modules-load.d/samsung-laptop.conf
    echo "options samsung_laptop force=1" > /etc/modprobe.d/samsung-laptop.conf
    echo "  + samsung_laptop (force=1, DMI не совпал)"
  else
    warn "samsung-laptop не загрузился. Лимит заряда и Fn-подсветка через этот модуль недоступны."
    warn "Яркость HD 4000 обычно живёт через i915, это нормально."
  fi

  # HD 4000 часто вкомпилирован в ядро: modprobe.d тогда не работает, дублируем в GRUB.
  log "Intel HD 4000: RC6 включён, PSR выключен, FBC включён"
  cat > /etc/modprobe.d/i915-np530.conf <<'EOF'
# Ivy Bridge HD 4000 (NP530U3B).
# RC6 — главный выигрыш по ваттам. PSR на этом поколении нет, держим 0.
# Если после ребута картинка мерцает — убери enable_fbc=1 и i915.enable_fbc=1 из GRUB.
options i915 enable_rc6=1 enable_fbc=1 enable_psr=0 semaphores=1
EOF
  if [[ -f /etc/default/grub ]]; then
    cp -n /etc/default/grub /etc/default/grub.bak-np530u3b
    add_grub_param "i915.enable_rc6=1"
    add_grub_param "i915.enable_fbc=1"
    add_grub_param "i915.enable_psr=0"
    update-grub >/dev/null 2>&1 || warn "update-grub не отработал"
  fi

  sensors-detect --auto >/dev/null 2>&1 || true

  log "Проверка: устройства PCI без драйвера"
  NODRV="$(lspci -nnk | awk '/^[0-9a-f]{2}:/{ if (dev!="" && !drv) print dev; dev=$0; drv=0; next } /Kernel driver in use:/{drv=1} END{ if (dev!="" && !drv) print dev }' || true)"
  if [[ -n "$NODRV" ]]; then
    warn "У этих устройств нет драйвера:"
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
  # tlp-pd из backports отдаёт слайдер KDE (performance / balanced / power-saver) в TLP.
  if [[ -f /etc/apt/sources.list.d/debian-backports.sources || -f /etc/apt/sources.list.d/backports.list ]]; then
    apt-get update >/dev/null || true
  fi
  if apt-cache show tlp-pd >/dev/null 2>&1; then
    apt-get install -y -t trixie-backports tlp tlp-rdw tlp-pd >/dev/null 2>&1 \
      && echo "  + tlp tlp-rdw tlp-pd (backports)" \
      || try_install tlp tlp-rdw
  else
    try_install tlp tlp-rdw
  fi
  try_install thermald powertop

  SCALING_DRV="$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver 2>/dev/null || echo none)"
  if [[ "$SCALING_DRV" == "intel_pstate" ]]; then
    # у intel_pstate governor powersave — это динамический режим, не "минималка"
    GOV_AC=powersave
    GOV_BAT=powersave
  else
    GOV_AC=schedutil
    GOV_BAT=schedutil
  fi

  log "Конфиг TLP (/etc/tlp.d/50-np530u3b.conf)"
  mkdir -p /etc/tlp.d
  cat > /etc/tlp.d/50-np530u3b.conf <<EOF
# Samsung NP530U3B, Ivy Bridge, SATA SSD. Сгенерировано power.sh
# Драйвер частоты на момент генерации: $SCALING_DRV
TLP_ENABLE=1

# --- CPU. Турбо на батарее выключен: i5-3317U и так 1.7 ГГц базы, турбо 2.6 жрёт батарею.
CPU_SCALING_GOVERNOR_ON_AC=$GOV_AC
CPU_SCALING_GOVERNOR_ON_BAT=$GOV_BAT
CPU_SCALING_GOVERNOR_ON_SAV=$GOV_BAT
CPU_ENERGY_PERF_POLICY_ON_AC=balance_performance
CPU_ENERGY_PERF_POLICY_ON_BAT=balance_power
CPU_ENERGY_PERF_POLICY_ON_SAV=power
CPU_MAX_PERF_ON_AC=100
CPU_MAX_PERF_ON_BAT=80
CPU_MAX_PERF_ON_SAV=50
CPU_BOOST_ON_AC=1
CPU_BOOST_ON_BAT=0
CPU_BOOST_ON_SAV=0

# --- SATA SSD. min_power на части SSD даёт лаги, med_power_with_dipm — нормальный компромисс.
SATA_LINKPWR_ON_AC=max_performance
SATA_LINKPWR_ON_BAT=med_power_with_dipm
SATA_LINKPWR_ON_SAV=med_power_with_dipm
AHCI_RUNTIME_PM_ON_AC=on
AHCI_RUNTIME_PM_ON_BAT=auto
AHCI_RUNTIME_PM_TIMEOUT=15

# APM диска: 254 = не парковать головки. На SSD это правильно, на живом HDD будет чуть шумнее, но без щелчков.
DISK_DEVICES="sda sdb nvme0n1"
DISK_APM_LEVEL_ON_AC="254 254 254"
DISK_APM_LEVEL_ON_BAT="254 254 254"
DISK_APM_LEVEL_ON_SAV="254 254 254"

# --- PCIe / runtime PM. i915 не трогаем runtime PM: на HD 4000 это ломает пробуждение. RC6 делает графику сам.
PCIE_ASPM_ON_AC=default
PCIE_ASPM_ON_BAT=powersave
PCIE_ASPM_ON_SAV=powersave
RUNTIME_PM_ON_AC=on
RUNTIME_PM_ON_BAT=auto
RUNTIME_PM_ON_SAV=auto
RUNTIME_PM_DRIVER_DENYLIST="mei_me nouveau i915 amdgpu radeon"

# --- USB, Wi-Fi, звук
USB_AUTOSUSPEND=1
USB_EXCLUDE_AUDIO=1
USB_EXCLUDE_PHONE=1
USB_EXCLUDE_PRINTER=1
WIFI_PWR_ON_AC=off
WIFI_PWR_ON_BAT=on
WIFI_PWR_ON_SAV=on
SOUND_POWER_SAVE_ON_AC=0
SOUND_POWER_SAVE_ON_BAT=10
SOUND_POWER_SAVE_ON_SAV=10
SOUND_POWER_SAVE_CONTROLLER=Y

NMI_WATCHDOG=0
RESTORE_DEVICE_STATE_ON_STARTUP=0
MAX_LOST_WORK_SECS_ON_AC=15
MAX_LOST_WORK_SECS_ON_BAT=60
EOF
  if [[ "$BT_OFF" == "1" ]]; then
    echo 'DEVICES_TO_DISABLE_ON_STARTUP="bluetooth"' >> /etc/tlp.d/50-np530u3b.conf
  fi

  systemctl enable --now tlp thermald >/dev/null 2>&1 || true
  systemctl enable --now tlp-pd >/dev/null 2>&1 || true
  systemctl mask systemd-rfkill.service systemd-rfkill.socket >/dev/null 2>&1 || true
  tlp start >/dev/null 2>&1 || warn "tlp start вернул ошибку, смотри: sudo tlp-stat -c"

  if [[ "$PCIE_ASPM_FORCE" == "1" && -f /etc/default/grub ]]; then
    cp -n /etc/default/grub /etc/default/grub.bak-np530u3b
    add_grub_param "pcie_aspm=force"
    update-grub >/dev/null 2>&1 || warn "update-grub не отработал"
    warn "pcie_aspm=force включён. Если ноут не загрузится: в GRUB нажми e и сотри pcie_aspm=force."
  fi

  log "sysctl: реже сбрасывать грязные страницы на диск"
  cat > /etc/sysctl.d/98-laptop-power.conf <<'EOF'
vm.dirty_writeback_centisecs=1500
vm.dirty_expire_centisecs=1500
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
  echo "Режимы сна ядра: $(cat /sys/power/mem_sleep 2>/dev/null || echo неизвестно)  (в [] активный, deep = S3)"
  if ! swapon --show=TYPE,NAME --noheadings 2>/dev/null | grep -qE '^(partition|file)'; then
    warn "Дискового swap нет (только zram), гибернация не заработает. Сон в память работает."
  fi

  log "Платформенные ручки Samsung (заряд, silent/normal)"
  cat > /usr/local/sbin/np530-platform <<EOF
#!/bin/bash
# Применяет лимит заряда и performance_level, если модуль samsung_laptop поднялся.
CHARGE_LIMIT=${BATTERY_LIMIT}
set -u

plat=""
for d in /sys/devices/platform/samsung /sys/devices/platform/samsung-laptop /sys/bus/platform/devices/samsung; do
  if [[ -d "\$d" ]]; then
    plat="\$d"
    break
  fi
done
[[ -n "\$plat" ]] || exit 0

if [[ "\$CHARGE_LIMIT" == "1" && -w "\$plat/battery_life_extender" ]]; then
  echo 1 > "\$plat/battery_life_extender" 2>/dev/null || true
fi

# Новый интерфейс ядра (charge_types), если есть. "Long Life" = те же ~80%.
if [[ "\$CHARGE_LIMIT" == "1" ]]; then
  for ps in /sys/class/power_supply/BAT*; do
    [[ -w "\$ps/charge_types" ]] || continue
    echo "Long Life" > "\$ps/charge_types" 2>/dev/null || true
  done
fi

ac=1
for m in /sys/class/power_supply/{AC,ADP,ACAD}*/online; do
  [[ -r "\$m" ]] || continue
  ac="\$(cat "\$m" 2>/dev/null || echo 1)"
  break
done
if [[ -w "\$plat/performance_level" ]]; then
  if [[ "\$ac" == "0" ]]; then
    echo silent > "\$plat/performance_level" 2>/dev/null || echo low > "\$plat/performance_level" 2>/dev/null || true
  else
    echo normal > "\$plat/performance_level" 2>/dev/null || echo high > "\$plat/performance_level" 2>/dev/null || true
  fi
fi
exit 0
EOF
  chmod 755 /usr/local/sbin/np530-platform

  cat > /etc/udev/rules.d/99-np530-platform.rules <<'EOF'
ACTION=="add|change", SUBSYSTEM=="power_supply", ENV{POWER_SUPPLY_TYPE}=="Mains", RUN+="/usr/local/sbin/np530-platform"
EOF
  cat > /etc/systemd/system/np530-platform.service <<'EOF'
[Unit]
Description=Samsung NP530 charge limit and performance level
After=systemd-modules-load.service
ConditionPathExists=/usr/local/sbin/np530-platform

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/np530-platform
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload || true
  systemctl enable --now np530-platform.service >/dev/null 2>&1 || true
  /usr/local/sbin/np530-platform || true
  if [[ "$BATTERY_LIMIT" == "1" ]]; then
    if [[ -r /sys/devices/platform/samsung/battery_life_extender ]]; then
      echo "  + заряд ограничен ~80%"
    else
      warn "battery_life_extender сейчас недоступен. После ребута сервис np530-platform попробует ещё раз."
    fi
  else
    echo "  лимит заряда выключен (BATTERY_LIMIT=0), батарея заряжается до 100%"
  fi

  cat > /usr/local/bin/np530-power <<'EOF'
#!/usr/bin/env bash
# Быстрая проверка настроек питания NP530U3B
echo "== CPU =="
echo "драйвер:  $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver 2>/dev/null)"
echo "governor: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)"
echo "частота:  $(awk '{printf "%d МГц\n", $1/1000}' /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null)"
if [[ -r /sys/devices/system/cpu/intel_pstate/no_turbo ]]; then
  t="$(cat /sys/devices/system/cpu/intel_pstate/no_turbo)"
  if [[ "$t" == "1" ]]; then echo "турбо:    выключен"; else echo "турбо:    разрешён"; fi
fi

echo
echo "== Intel HD 4000 (i915) =="
for p in enable_rc6 enable_fbc enable_psr; do
  if [[ -r "/sys/module/i915/parameters/$p" ]]; then
    echo "$p=$(cat "/sys/module/i915/parameters/$p")"
  else
    echo "$p=нет (параметры применятся после ребута, если i915 вкомпилирован)"
  fi
done
echo -n "RC6 residency, мс: "
cat /sys/class/drm/card0/power/rc6_residency_ms 2>/dev/null || echo "нет данных"

echo
echo "== SATA link power =="
cat /sys/class/scsi_host/host*/link_power_management_policy 2>/dev/null | sort | uniq -c || echo "нет"

echo
echo "== PCIe ASPM =="
cat /sys/module/pcie_aspm/parameters/policy 2>/dev/null || echo "нет"

echo
echo "== Samsung platform =="
for f in /sys/devices/platform/samsung/battery_life_extender /sys/devices/platform/samsung/performance_level; do
  if [[ -r "$f" ]]; then
    echo "$(basename "$f")=$(cat "$f")"
  fi
done

echo
echo "== Батарея =="
for b in /sys/class/power_supply/BAT*; do
  [[ -d "$b" ]] || continue
  echo "$(basename "$b"): $(cat "$b/status" 2>/dev/null) $(cat "$b/capacity" 2>/dev/null)%"
  [[ -r "$b/power_now" ]] && awk '{printf "потребление: %.1f Вт\n", $1/1000000}' "$b/power_now"
  if [[ -r "$b/energy_full" && -r "$b/energy_full_design" ]]; then
    awk -v f="$(cat "$b/energy_full")" -v d="$(cat "$b/energy_full_design")" 'BEGIN{ if (d>0) printf "износ: ёмкость %.0f%% от заводской\n", f/d*100 }'
  elif [[ -r "$b/charge_full" && -r "$b/charge_full_design" ]]; then
    awk -v f="$(cat "$b/charge_full")" -v d="$(cat "$b/charge_full_design")" 'BEGIN{ if (d>0) printf "износ: ёмкость %.0f%% от заводской\n", f/d*100 }'
  fi
  [[ -r "$b/charge_types" ]] && echo "charge_types: $(cat "$b/charge_types")"
done

echo
echo "== Температуры =="
sensors 2>/dev/null | grep -E 'Core|temp1|Package' || echo "sensors не настроен"
echo
echo "Подробно: sudo tlp-stat -s -c -p -b"
echo "Кто жрёт: sudo powertop"
echo "На батарее, тусклый экран, простой: у живого NP530U3B обычно 6–9 Вт"
EOF
  chmod 755 /usr/local/bin/np530-power
fi

log "Готово. Желательно перезагрузиться: sudo reboot"
echo "После ребута: np530-power"
echo "Слайдер питания в KDE заработает, если встал пакет tlp-pd (systemctl status tlp-pd)."
echo "Лимит ~80% снимается так: sudo BATTERY_LIMIT=0 bash power.sh   (или скачай его заново)"
