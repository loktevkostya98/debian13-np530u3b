# debian13-np530u3b

Пост-установка Samsung NP530U3B (Ivy Bridge, Intel HD 4000, SATA SSD) на Debian 13 + KDE Plasma.
Питание, репозитории, темы, обои, zsh.

## Одна команда из zsh

Из обычного пользователя, не из root и не из `sudo -i`:

```zsh
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/setup.zsh -o /tmp/np530-setup.zsh && sudo zsh /tmp/np530-setup.zsh
```

Если `zsh` ещё не стоит:

```zsh
sudo apt-get update && sudo apt-get install -y zsh curl ca-certificates && curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/setup.zsh -o /tmp/np530-setup.zsh && sudo zsh /tmp/np530-setup.zsh
```

`setup.zsh` по очереди гоняет `install.sh`, `power.sh`, `extras.sh`, `extras2.sh`.
По умолчанию заряд режется примерно до 80% (`BATTERY_LIMIT=1`), чтобы старая батарея не пухла на зарядке.

Легче, без Chrome / VS Code / Android / Steam / Docker:

```zsh
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/setup.zsh -o /tmp/np530-setup.zsh && sudo WITH_CHROME=0 WITH_VSCODE=0 WITH_ANDROID=0 WITH_GAMES=0 WITH_DOCKER=0 zsh /tmp/np530-setup.zsh
```

Заряд до 100%:

```zsh
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/setup.zsh -o /tmp/np530-setup.zsh && sudo BATTERY_LIMIT=0 zsh /tmp/np530-setup.zsh
```

После скрипта: `sudo reboot`, затем `np530-power`.

Не качай скрипт через `curl | sudo zsh`. sudo съест пароль из того же stdin, что и скрипт, и установка молча сломается.

## Что делает install.sh

- включает contrib / non-free / non-free-firmware, обновляет систему
- микрокод Intel, прошивки Wi-Fi (Atheros / Intel / Broadcom), Bluetooth
- Intel HD Graphics: mesa, VA-API (i965), intel-gpu-tools
- TLP + thermald, fstrim.timer, zram (zstd), swappiness=10
- ufw с открытым KDE Connect
- софт: git, htop/btop, LibreOffice (RU), VLC, Timeshift, GParted, Krita, Firefox ESR и др.
- репозитории VS Code и Google Chrome, Flatpak + Flathub
- `setup.zsh` дополнительно подключает `trixie-backports` (pin 100, само ничего не обновляет)

Отдельный запуск:

```bash
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/install.sh -o /tmp/np530-install.sh && sudo bash /tmp/np530-install.sh
```

Без Chrome / VS Code / flatpak-приложений: `sudo WITH_CHROME=0 WITH_VSCODE=0 WITH_FLATPAK_APPS=0 bash /tmp/np530-install.sh`.

## Питание и чипсет (`power.sh`)

```bash
curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/power.sh -o /tmp/np530-power.sh && sudo bash /tmp/np530-power.sh
```

Опции: `BATTERY_LIMIT=1` (лимит ~80%), `PCIE_ASPM_FORCE=1` (в GRUB, на части BIOS вешает загрузку — по умолчанию выключено), `BT_OFF=1`. Части: `WITH_DRIVERS=0`, `WITH_POWER=0`.

Под этот ноут:

- i915: `enable_rc6=1`, `enable_fbc=1`, `enable_psr=0`. На HD 4000 RC6 даёт основной выигрыш. Если после ребута мерцает картинка — убери `i915.enable_fbc=1` из `/etc/default/grub` и `sudo update-grub`
- TLP: турбо выключен на батарее, governor под `intel_pstate` или `schedutil`, SATA `med_power_with_dipm`, ASPM powersave на батарее, runtime PM не трогает i915 (на этом GPU ломает сон)
- если в backports есть `tlp-pd`, слайдер питания KDE крутит профили TLP, а не `power-profiles-daemon` (он сносится, они конфликтуют)
- thermald, реже сбрасывать кэш на диск, крышка = suspend
- `samsung_laptop`: если DMI не совпал, модуль грузится с `force=1`. На батарее `performance_level=silent`, от сети `normal`. Лимит заряда, если `BATTERY_LIMIT=1`
- `np530-power` показывает governor, турбо, RC6, SATA, ASPM, износ батареи и потребление в ваттах
- гибернация не работает: swap только в zram

На батарее, тусклый экран, простой: обычно 6–9 Вт, если батарея ещё живая.

## Плюшки: терминал (`extras.sh`)

Отключаемые части: `WITH_FONT=0`, `WITH_KDE_TWEAKS=0`, `WITH_SYSTEM_EXTRAS=0`.

- zsh по умолчанию: автоподсказки, подсветка синтаксиса, история 50к
- starship, fzf (Ctrl+R / Ctrl+T), zoxide (`z папка`), FiraCode Nerd Font
- eza, bat, fd, ripgrep, delta, lazygit, ncdu, duf, btop, fastfetch, neovim, tmux
- алиасы: `ll`, `lt`, `lg`, `upd`, `clean`, `ports`, `myip`, `extract`, `mkcd`
- конфиги git (delta), tmux, nvim, профиль Konsole `Plushki`
- Baloo выключен, анимации быстрее
- earlyoom, автообновления безопасности, быстрее выключение, SMART
- старый `~/.zshrc` сохраняется как `~/.zshrc.bak-pre-extras`

## Плюшки 2: Android, Docker, игры, оформление (`extras2.sh`)

Отключаемые части: `WITH_ANDROID=0`, `WITH_DOCKER=0`, `WITH_GAMES=0`, `WITH_BACKUPS=0`, `WITH_LEARN=0`, `WITH_LOOKS=0`, `WAYDROID_GAPPS=0`.

- Waydroid, команда `apk-install файл.apk`, двойной клик по .apk, `waydroid-arm`. Нужна сессия Plasma (Wayland)
- AppImage: libfuse + Gear Lever
- Docker + docker-compose (группа `docker` = по сути root, заработает после перелогина)
- Steam, Wine, gamemode, mangohud
- Timeshift, 3 последних недельных снимка системы, `/home` не входит
- `~/Обучение` со ссылками на русские учебники, Thonny, KTurtle
- Papirus-Dark, Kvantum, темы Layan / Orchis / WhiteSur, шрифты Inter / JetBrains Mono / Roboto
- обои в `~/Pictures/Wallpapers` (системные + WhiteSur), Variety
