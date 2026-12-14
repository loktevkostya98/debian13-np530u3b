#!/usr/bin/env bash
# linux-repos.sh: репозитории Linux. Только показывает, в системе ничего не меняет.
# Использование: ./linux-repos.sh [local|catalog|all]   (без аргумента: local + catalog)

cucumber() {
cat <<'EOF'
      _
    _| |_
   /  o  \
  |  o   o|
  |    o  |
  | o     |   ОГУРЧИК
  |   o  o|
  | o     |
   \_____/
EOF
}

section() { printf '\n=== %s ===\n' "$1"; }

local_repos() {
    section "Подключено в этой системе"
    if command -v apt-cache >/dev/null; then
        apt-cache policy | grep -E 'https?://' | awk '{$1=""; print}' | sort -u
    elif command -v dnf >/dev/null; then
        dnf repolist --all
    elif command -v zypper >/dev/null; then
        zypper repos -u
    elif command -v pacman-conf >/dev/null; then
        pacman-conf --repo-list
    elif [ -f /etc/apk/repositories ]; then
        grep -v '^#' /etc/apk/repositories
    else
        echo "Пакетный менеджер не распознан"
    fi
    command -v flatpak >/dev/null && { section "Flatpak"; flatpak remotes --columns=name,url; }
    command -v snap >/dev/null && { section "Snap"; echo "snapcraft.io (один общий магазин)"; }
}

catalog() {
    section "Основные репозитории"
    awk -F'|' '{printf "%-20s %s\n", $1, $2}' <<'EOF'
Debian|http://deb.debian.org/debian
Debian Security|http://security.debian.org/debian-security
Ubuntu|http://archive.ubuntu.com/ubuntu
Ubuntu Ports (ARM)|http://ports.ubuntu.com/ubuntu-ports
Linux Mint|http://packages.linuxmint.com
Kali|http://http.kali.org/kali
Raspberry Pi|http://archive.raspberrypi.com/debian
Fedora|https://dl.fedoraproject.org/pub/fedora/linux
EPEL|https://dl.fedoraproject.org/pub/epel
RPM Fusion|https://rpmfusion.org
Rocky Linux|https://dl.rockylinux.org/pub/rocky
AlmaLinux|https://repo.almalinux.org/almalinux
openSUSE|https://download.opensuse.org
Arch Linux|https://geo.mirror.pkgbuild.com
AUR|https://aur.archlinux.org
Manjaro|https://repo.manjaro.org
Alpine|https://dl-cdn.alpinelinux.org/alpine
Void|https://repo-default.voidlinux.org
Gentoo|https://distfiles.gentoo.org
NixOS|https://cache.nixos.org
Flathub|https://dl.flathub.org/repo
Snap Store|https://snapcraft.io/store
Docker|https://download.docker.com/linux
EOF
}

repology_all() {
    section "Все репозитории, известные Repology"
    local list
    list=$(curl -fsSL -A "linux-repos.sh (личный скрипт)" \
        https://repology.org/repositories/statistics |
        grep -oE 'href="/repository/[^"/?#]+' | sed 's|.*/||' | sort -u)
    if [ -z "$list" ]; then
        echo "Не получилось скачать: проверь сеть или открой https://repology.org/repositories/statistics" >&2
        return 1
    fi
    echo "$list"
    echo "Всего: $(echo "$list" | wc -l)"
}

cucumber
case "${1:-}" in
    local)   local_repos ;;
    catalog) catalog ;;
    all)     repology_all ;;
    "")      local_repos; catalog ;;
    *)       echo "Использование: $0 [local|catalog|all]" >&2; exit 1 ;;
esac
