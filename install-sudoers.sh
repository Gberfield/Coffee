#!/bin/bash
# Optional: let Coffee turn `pmset disablesleep` on and off without an admin
# password prompt. Allows exactly these two commands for your account:
#   /usr/bin/pmset -a disablesleep 0
#   /usr/bin/pmset -a disablesleep 1
# Run:     sudo ./install-sudoers.sh
# Remove:  sudo rm /etc/sudoers.d/coffee-disablesleep
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "Run with sudo." >&2; exit 1; }
user="${SUDO_USER:?run it with sudo from your own account}"
file=/etc/sudoers.d/coffee-disablesleep
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
cat > "$tmp" <<EOF
# Coffee menu bar app (~/Projects/Coffee): lid-closed no-sleep toggle.
$user ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1
EOF
visudo -cf "$tmp"
install -m 0440 -o root -g wheel "$tmp" "$file"
visudo -c
echo "Installed $file"
