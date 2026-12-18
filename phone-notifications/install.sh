#!/usr/bin/env bash
# Phone notifications widget (idempotent): bar button with the notification count + side panel (feed, reply, actions,
# dismiss, Clear all + Undo, history, app rules) on top of NectarLink's local API (see ../nectarlink-api/).
set -euo pipefail
REPO="$(cd "$(dirname "$0")" && pwd)"
Q="$HOME/.config/quickshell/ii"; BAR="$Q/modules/ii/bar/BarContent.qml"
BACKUP="$HOME/backups/phone-notifications/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP"; cp "$BAR" "$Q/modules/common/Config.qml" "$Q/modules/settings/BarConfig.qml" "$Q/services/TrayService.qml" "$BACKUP/"
"$REPO/../widget-base/install.sh"   # shared panel behavior (WidgetBase.qml)
for f in PhoneNotifButton PhoneNotifStore PhoneNotifPanel PhoneChatView PhoneThreadView; do
  [ -f "$Q/modules/ii/bar/$f.qml" ] && cp "$Q/modules/ii/bar/$f.qml" "$BACKUP/"
  install -Dm644 "$REPO/$f.qml" "$Q/modules/ii/bar/$f.qml"
done
rm -f "$Q/modules/ii/bar/PhoneNotifCard.qml" "$Q/modules/ii/bar/PhoneNotifHistoryRow.qml" "$Q/modules/ii/bar/PhoneNotifRuleRow.qml"   # replaced by the ported NectarLink components
rm -rf "$Q/modules/ii/bar/nectar"; cp -r "$REPO/nectar" "$Q/modules/ii/bar/nectar"   # NectarLink's own QML: Theme, components (see nectar/README.md)
install -Dm755 "$REPO/phone-notifications.sh" "$HOME/.config/hypr/custom/phone-notifications.sh"
python3 "$REPO/bar-slot.py" "$Q"   # own bar slot + Settings switch (like Mail, Docker, ...)
# The phone button replaces NectarLink's own tray icon: hide it from the tray (idempotent)
python3 - "$Q/services/TrayService.qml" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
if "nectarlink" not in s:
    s = s.replace("SystemTray.items.values.filter(i => (", "SystemTray.items.values.filter(i => (!`${i.id} ${i.title}`.toLowerCase().includes(\"nectarlink\") && ")
    open(p, "w").write(s)
PY
echo "Done. Restart the shell: qs -c ii kill; nohup qs -c ii >/dev/null 2>&1 & disown"
# autostart: start NectarLink hidden (parked on a hidden special workspace, not focused)
mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/nectarlink.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=NectarLink
Comment=Link your Android phone and PC
Exec=$HOME/.config/hypr/custom/phone-notifications.sh start
Icon=nectarlink
Terminal=false
Categories=Utility;Network;
StartupNotify=false
X-GNOME-Autostart-enabled=true
DESK
