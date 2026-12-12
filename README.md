# debian13-np530u3b

Пост-установочный скрипт для Samsung NP530U3B (Intel i3, 8 ГБ, SATA SSD) на Debian 13 + KDE Plasma.

## Установка одной командой

```bash
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/install.sh | sudo bash
```

Без Chrome / VS Code / flatpak-приложений:

```bash
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/install.sh | sudo WITH_CHROME=0 WITH_VSCODE=0 WITH_FLATPAK_APPS=0 bash
```

## Что делает

- включает contrib / non-free / non-free-firmware, обновляет систему
- микрокод Intel, прошивки Wi-Fi (Atheros / Intel / Broadcom), Bluetooth
- Intel HD Graphics: mesa, VA-API (i965), intel-gpu-tools
- TLP + thermald (батарея и нагрев), fstrim.timer, zram (zstd), swappiness=10
- ufw с открытым KDE Connect
- софт: git, htop/btop, LibreOffice (RU), VLC, Timeshift, GParted, Krita, Firefox ESR и др.
- репозитории VS Code и Google Chrome, Flatpak + Flathub
