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

## Плюшки: терминал и тюнинг (`extras.sh`)

Запускать после `install.sh`, тоже через sudo из-под обычного пользователя:

```bash
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/extras.sh | sudo bash
```

Всё сразу одной строкой:

```bash
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/install.sh | sudo bash && curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/extras.sh | sudo bash
```

Отключаемые части: `WITH_FONT=0`, `WITH_KDE_TWEAKS=0`, `WITH_SYSTEM_EXTRAS=0`.

- zsh по умолчанию: автоподсказки, подсветка синтаксиса, история 50к, умное дополнение
- starship (промпт), fzf (Ctrl+R / Ctrl+T), zoxide (`z папка`), FiraCode Nerd Font
- eza, bat, fd, ripgrep, delta, lazygit, ncdu, duf, btop, fastfetch, neovim, tmux
- алиасы: `ll`, `lt`, `lg`, `upd` (обновить всё), `clean`, `ports`, `myip`, `extract`, `mkcd`
- конфиги git (delta, rebase, алиасы), tmux (мышь, `|` и `-` для сплита), nvim, профиль Konsole
- тюнинг KDE: отключён индексатор Baloo, анимации быстрее
- earlyoom, автообновления безопасности, быстрее выключение, SMART-мониторинг SSD
- старый `~/.zshrc` сохраняется как `~/.zshrc.bak-pre-extras`

## Плюшки 2: Android, Docker, игры, обучалка, оформление (`extras2.sh`)

```bash
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/extras2.sh | sudo bash
```

Всё одной строкой (три скрипта подряд):

```bash
for s in install extras extras2; do curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/$s.sh | sudo bash || break; done
```

Отключаемые части: `WITH_ANDROID=0`, `WITH_DOCKER=0`, `WITH_GAMES=0`, `WITH_BACKUPS=0`, `WITH_LEARN=0`, `WITH_LOOKS=0`, `WAYDROID_GAPPS=0`.

- **APK:** Waydroid (Android в контейнере), команда `apk-install файл.apk`, двойной клик по .apk, `waydroid-arm` для ARM-приложений. Нужна Wayland-сессия Plasma
- **AppImage:** libfuse + Gear Lever
- **Docker** + docker-compose (пользователь добавляется в группу docker)
- **Игры:** Steam, Wine + winetricks, gamemode, mangohud
- **Бэкапы:** Timeshift, еженедельные снапшоты системы (без /home, Docker и Waydroid), хранится 3 последних
- **Обучалка (RU):** Thonny, KTurtle, папка `~/Обучение` со ссылками на учебники и курсы на русском
- **Оформление:** Papirus, Kvantum, темы Layan / Orchis / WhiteSur, шрифты Inter / JetBrains Mono / Roboto, обои в `~/Pictures/Wallpapers`, Variety, "Картинка дня" в настройках обоев KDE

## Питание и драйверы чипсета (`power.sh`)

```bash
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/power.sh | sudo bash
```

Опции (по умолчанию выключены): `BATTERY_LIMIT=1` (лимит заряда ~80% через samsung-laptop), `PCIE_ASPM_FORCE=1` (`pcie_aspm=force` в GRUB, на части BIOS вешает систему), `BT_OFF=1` (Bluetooth выключен при старте). Отключить части: `WITH_DRIVERS=0`, `WITH_POWER=0`.

```bash
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/power.sh | sudo BATTERY_LIMIT=1 BT_OFF=1 bash
```

- в Linux драйверы чипсета это модули ядра: скрипт подгружает SMBus (i2c-i801), датчики (coretemp), картридер, USB, звук, ставит прошивки и микрокод
- показывает PCI-устройства без драйвера и прошивки, которые ядро не нашло
- TLP-профиль под этот ноут: governor, SATA DIPM, ASPM, runtime PM, USB, Wi-Fi и звук на батарее
- thermald, sysctl (меньше пробуждений диска), поведение крышки
- `np530-power`: проверка governor, SATA, ASPM, RC6, износа батареи и потребления в ваттах
- гибернация не работает: swap только в zram
