#!/bin/bash
# Install Coffee.app into ~/Applications and start it at every login through a
# LaunchAgent. `install.sh --uninstall` stops it and removes both.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
label=com.gberfield.coffee
dest="$HOME/Applications/Coffee.app"
plist="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"

launchctl bootout "$domain/$label" 2>/dev/null || true

if [ "${1:-}" = "--uninstall" ]; then
  rm -f "$plist"
  rm -rf "$dest"
  echo "Removed $label and $dest."
  echo "pmset disablesleep is left as it is: $(pmset -g | awk '/SleepDisabled/ {print $2}')"
  exit 0
fi

[ -d "$here/build/Coffee.app" ] || "$here/build.sh"
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$dest"
cp -R "$here/build/Coffee.app" "$dest"
sed "s#@APP@#$dest#" "$here/$label.plist" > "$plist"
plutil -lint "$plist"
launchctl bootstrap "$domain" "$plist"
echo "Installed $dest; $label starts it now and at every login."
