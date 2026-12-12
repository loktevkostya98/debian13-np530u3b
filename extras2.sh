#!/usr/bin/env bash
# Плюшки 2: Android/APK (Waydroid), Docker, игры (Steam/Wine), бэкапы Timeshift,
# AppImage, обучалка по программированию на русском, обои и темы для KDE.
# Запуск: curl -fsSL https://raw.githubusercontent.com/loktevkostya98/debian13-np530u3b/main/extras2.sh | sudo bash
# Отключить части: WITH_ANDROID=0 WITH_DOCKER=0 WITH_GAMES=0 WITH_BACKUPS=0 WITH_LEARN=0 WITH_LOOKS=0
# Waydroid без Google-сервисов: WAYDROID_GAPPS=0

set -Eeuo pipefail

WITH_ANDROID="${WITH_ANDROID:-1}"
WITH_DOCKER="${WITH_DOCKER:-1}"
WITH_GAMES="${WITH_GAMES:-1}"
WITH_BACKUPS="${WITH_BACKUPS:-1}"
WITH_LEARN="${WITH_LEARN:-1}"
WITH_LOOKS="${WITH_LOOKS:-1}"
WAYDROID_GAPPS="${WAYDROID_GAPPS:-1}"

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

try_install() {
  for p in "$@"; do
    apt-get install -y "$p" >/dev/null 2>&1 && echo "  + $p" || warn "пакет $p не поставился, пропускаю"
  done
}

apt-get update

# ================================================================ 1. AppImage + Flatpak-менеджер
log "Поддержка AppImage"
try_install libfuse2t64 libfuse2 fuse3
if command -v flatpak >/dev/null; then
  flatpak install -y --noninteractive flathub it.mijorus.gearlever >/dev/null 2>&1 \
    || warn "Gear Lever (менеджер AppImage) не поставился"
fi

# ================================================================ 2. Android / APK
if [[ "$WITH_ANDROID" == "1" ]]; then
  log "Android-приложения (APK) через Waydroid"
  warn "Нужна Wayland-сессия Plasma (выбирается на экране входа слева внизу) и ~4 ГБ места"
  try_install kwin-wayland adb

  if ! command -v waydroid >/dev/null; then
    apt-get install -y waydroid >/dev/null 2>&1 || {
      warn "waydroid нет в apt, подключаю официальный репозиторий"
      curl -fsSL https://repo.waydro.id | bash || warn "репозиторий Waydroid не подключился"
      apt-get install -y waydroid || warn "Waydroid не поставился"
    }
  fi

  if command -v waydroid >/dev/null; then
    # фаервол из install.sh режет сеть Android: открываем DHCP/DNS и форвардинг
    if command -v ufw >/dev/null; then
      ufw allow 53 >/dev/null 2>&1 || true
      ufw allow 67 >/dev/null 2>&1 || true
      ufw default allow routed >/dev/null 2>&1 || true
    fi

    systemctl enable --now waydroid-container >/dev/null 2>&1 || warn "waydroid-container не стартовал (проверь ядро: binder)"

    if [[ ! -d /var/lib/waydroid/images ]]; then
      if [[ "$WAYDROID_GAPPS" == "1" ]]; then
        waydroid init -s GAPPS -f || warn "waydroid init не удался, повтори: sudo waydroid init -s GAPPS -f"
      else
        waydroid init -f || warn "waydroid init не удался, повтори: sudo waydroid init -f"
      fi
    fi

    # Команда apk-install: стартует Waydroid при необходимости и ставит APK
    cat > /usr/local/bin/apk-install <<'EOF'
#!/usr/bin/env bash
# apk-install файл.apk [ещё.apk ...]
if [[ $# -eq 0 ]]; then echo "Использование: apk-install файл.apk"; exit 1; fi
if ! waydroid status 2>/dev/null | grep -q "Session:.*RUNNING"; then
  echo "Запускаю сессию Waydroid..."
  nohup waydroid session start >/dev/null 2>&1 &
  for _ in $(seq 1 40); do
    waydroid status 2>/dev/null | grep -q "Session:.*RUNNING" && break
    sleep 2
  done
  sleep 5
fi
for f in "$@"; do
  echo "Ставлю: $f"
  waydroid app install "$f"
done
waydroid show-full-ui >/dev/null 2>&1 &
EOF
    chmod +x /usr/local/bin/apk-install

    # Двойной клик по .apk в Dolphin -> установка в Waydroid
    cat > /usr/share/applications/apk-install.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Установить APK (Waydroid)
Exec=apk-install %f
Icon=waydroid
Terminal=true
MimeType=application/vnd.android.package-archive;
Categories=System;
EOF
    update-desktop-database /usr/share/applications >/dev/null 2>&1 || true

    # Трансляция ARM -> x86 (многие APK собраны только под ARM)
    if [[ ! -d /opt/waydroid_script ]]; then
      git clone --depth 1 https://github.com/casualsnek/waydroid_script /opt/waydroid_script >/dev/null 2>&1 \
        || warn "waydroid_script не скачался"
    fi
    if [[ -d /opt/waydroid_script ]]; then
      cat > /usr/local/bin/waydroid-arm <<'EOF'
#!/usr/bin/env bash
# Ставит libhoudini (ARM-транслятор для Intel). Запускать после первого старта Waydroid.
set -e
cd /opt/waydroid_script
[[ -d venv ]] || python3 -m venv venv
venv/bin/pip install -q -r requirements.txt
sudo venv/bin/python3 main.py install libhoudini
echo "Готово. Перезапусти Waydroid: waydroid session stop && apk-install"
EOF
      chmod +x /usr/local/bin/waydroid-arm
    fi
  fi
fi

# ================================================================ 3. Docker
if [[ "$WITH_DOCKER" == "1" ]]; then
  log "Docker"
  try_install docker.io docker-compose
  systemctl enable --now docker >/dev/null 2>&1 || true
  usermod -aG docker "$TARGET_USER" || true
  warn "Группа docker = root-доступ. Заработает после перелогина."
fi

# ================================================================ 4. Игры: Steam, Wine
if [[ "$WITH_GAMES" == "1" ]]; then
  log "Игры: Steam, Wine, gamemode"
  dpkg --add-architecture i386
  apt-get update
  try_install steam-installer mesa-vulkan-drivers:i386 libgl1-mesa-dri:i386 \
              wine wine64 wine32:i386 winetricks gamemode mangohud
fi

# ================================================================ 5. Бэкапы Timeshift по расписанию
if [[ "$WITH_BACKUPS" == "1" ]]; then
  log "Timeshift: еженедельные снапшоты системы"
  apt-get install -y timeshift >/dev/null 2>&1 || true
  ROOT_FS="$(findmnt -no FSTYPE /)"
  ROOT_UUID="$(findmnt -no UUID /)"
  if [[ "$ROOT_FS" == "btrfs" ]]; then
    warn "Корень на btrfs, автонастройку Timeshift пропускаю, настрой вручную"
  elif [[ -n "$ROOT_UUID" ]]; then
    mkdir -p /etc/timeshift
    [[ -f /etc/timeshift/timeshift.json && ! -f /etc/timeshift/timeshift.json.bak ]] && \
      cp /etc/timeshift/timeshift.json /etc/timeshift/timeshift.json.bak
    cat > /etc/timeshift/timeshift.json <<EOF
{
  "backup_device_uuid" : "$ROOT_UUID",
  "parent_device_uuid" : "",
  "do_first_run" : "false",
  "btrfs_mode" : "false",
  "include_btrfs_home_for_backup" : "false",
  "include_btrfs_home_for_restore" : "false",
  "stop_cron_emails" : "true",
  "schedule_monthly" : "false",
  "schedule_weekly" : "true",
  "schedule_daily" : "false",
  "schedule_hourly" : "false",
  "schedule_boot" : "false",
  "count_monthly" : "2",
  "count_weekly" : "3",
  "count_daily" : "5",
  "count_hourly" : "6",
  "count_boot" : "5",
  "date_format" : "%Y-%m-%d %H:%M:%S",
  "exclude" : [
    "/root/**",
    "/home/**",
    "/var/lib/docker/**",
    "/var/lib/waydroid/**",
    "/var/cache/**",
    "/var/tmp/**"
  ],
  "exclude-apps" : []
}
EOF
    warn "Снапшоты только системы (/home исключён), хранится 3 последних недельных. Первый снимок: sudo timeshift --create"
  fi
fi

# ================================================================ 6. Обучалка по программированию (RU)
if [[ "$WITH_LEARN" == "1" ]]; then
  log "Обучалка: программы и ссылки на русском"
  try_install thonny kturtle python3-doc python3-tk idle

  LEARN_DIR="$TARGET_HOME/Обучение"
  mkdir -p "$LEARN_DIR"
  mklink() {  # имя_файла | заголовок | url
    cat > "$LEARN_DIR/$1.desktop" <<EOF
[Desktop Entry]
Type=Link
Name=$2
URL=$3
Icon=internet-web-browser
EOF
  }
  mklink "01-python-tutorial-ru"   "Python: официальный учебник (RU)"        "https://docs.python.org/ru/3/tutorial/"
  mklink "02-python-tutor"         "Python Tutor: пошаговая визуализация кода" "https://pythontutor.ru"
  mklink "03-code-basics"          "Code Basics: интерактивные курсы (Хекслет)" "https://ru.code-basics.com"
  mklink "04-learn-javascript"     "Современный учебник JavaScript"           "https://learn.javascript.ru"
  mklink "05-mdn-ru"               "MDN: веб-разработка (RU)"                 "https://developer.mozilla.org/ru/docs/Learn_web_development"
  mklink "06-metanit"              "METANIT: C#, Java, C++, Python, Go, JS"   "https://metanit.com"
  mklink "07-progit-ru"            "Pro Git (RU)"                             "https://git-scm.com/book/ru/v2"
  mklink "08-learn-git-branching"  "Learn Git Branching (игра, RU)"           "https://learngitbranching.js.org/?locale=ru_RU"
  mklink "09-losst"                "Losst: статьи и уроки по Linux"           "https://losst.ru"
  mklink "10-htmlacademy"          "HTML Academy"                             "https://htmlacademy.ru"

  cat > "$LEARN_DIR/README.md" <<'EOF'
# Обучение программированию (на русском)

Ссылки в этой папке открываются двойным кликом.

## С чего начать
1. **Thonny**: простая среда для Python, ставится вместе со скриптом (меню -> Разработка).
2. **Python Tutor** и **Code Basics**: пошаговые интерактивные уроки.
3. **Официальный учебник Python (RU)**: когда базовый синтаксис уже понятен.
4. **KTurtle**: рисование командами, подходит для первых шагов и детям.

## Дальше
- Веб: MDN, learn.javascript.ru, HTML Academy
- Универсально: METANIT (много языков)
- Git: Pro Git (RU) + игра Learn Git Branching
- Linux: Losst

Локальная справка по Python (англ.): в меню приложений, пакет python3-doc, или `pydoc3 -b`.
EOF
  chown -R "$TARGET_USER:$TARGET_USER" "$LEARN_DIR"
  chmod +x "$LEARN_DIR"/*.desktop
fi

# ================================================================ 7. Обои и темы
if [[ "$WITH_LOOKS" == "1" ]]; then
  log "Обои, темы, иконки, шрифты"
  try_install \
    plasma-workspace-wallpapers gnome-backgrounds desktop-base variety \
    papirus-icon-theme breeze-gtk-theme breeze-cursor-theme \
    qt6-style-kvantum qt5-style-kvantum kvantum \
    fonts-inter fonts-jetbrains-mono fonts-roboto

  # Папка с обоями: симлинки на системные коллекции + скачанные
  WALL_DIR="$TARGET_HOME/Pictures/Wallpapers"
  mkdir -p "$WALL_DIR"
  [[ -d /usr/share/wallpapers && ! -e "$WALL_DIR/kde" ]] && ln -s /usr/share/wallpapers "$WALL_DIR/kde"
  [[ -d /usr/share/backgrounds && ! -e "$WALL_DIR/system" ]] && ln -s /usr/share/backgrounds "$WALL_DIR/system"

  TMP="$(mktemp -d)"
  chown "$TARGET_USER:$TARGET_USER" "$TMP"

  # Коллекция обоев WhiteSur
  if as_user git clone --depth 1 -q https://github.com/vinceliuice/WhiteSur-wallpapers "$TMP/walls" 2>/dev/null; then
    mkdir -p "$WALL_DIR/WhiteSur"
    find "$TMP/walls" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) \
      -not -path '*/.git/*' -exec cp -n {} "$WALL_DIR/WhiteSur/" \; 2>/dev/null || true
  else
    warn "WhiteSur-wallpapers не скачались, пропускаю"
  fi

  # Темы KDE (ставятся в ~/.local/share, без root)
  for repo in Layan-kde Orchis-kde WhiteSur-kde; do
    if as_user git clone --depth 1 -q "https://github.com/vinceliuice/$repo" "$TMP/$repo" 2>/dev/null; then
      ( cd "$TMP/$repo" && as_user bash ./install.sh </dev/null >/dev/null 2>&1 ) \
        && echo "  + тема $repo" || warn "тема $repo не установилась"
    else
      warn "не скачалась тема $repo"
    fi
  done
  rm -rf "$TMP"
  chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/Pictures" "$TARGET_HOME/.local" 2>/dev/null || true

  # Иконки Papirus по умолчанию (остальное выбирается в настройках)
  if command -v kwriteconfig6 >/dev/null; then
    as_user kwriteconfig6 --file kdeglobals --group Icons --key Theme Papirus-Dark || true
  fi
fi

# ================================================================ Финал
log "Готово. Перезайди в сессию, чтобы применились группы и темы"
cat <<'EOF'

Что дальше:
  Android:  выбери на экране входа сеанс "Plasma (Wayland)", потом: apk-install файл.apk
            (или двойной клик по .apk). Если APK не запускается: waydroid-arm
            Если чёрный экран или вылеты: sudo waydroid upgrade, потом перезапусти сессию
  Темы:     Параметры системы -> Оформление -> Глобальная тема / Стиль приложений (Kvantum)
  Обои:     Рабочий стол -> Обои -> "Добавить папку": ~/Pictures/Wallpapers
            Или тип обоев "Картинка дня" (Bing, NASA, Wikipedia): сама обновляется
  Обучалка: папка ~/Обучение
  Бэкап:    sudo timeshift --create   (дальше сам раз в неделю)
EOF
