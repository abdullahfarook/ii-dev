#!/usr/bin/env bash
# Windows-like floating: remembers where each floating window was, puts it back when it floats again, and rescues
# floating windows that end up off every monitor (after a float/tile toggle, workspace switch or monitor change).
# Uses real monitor rectangles from Hyprland (a monitor is not always at 0,0). Single instance, event driven.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/float-keeper.lock"; flock -n 9 || exit 0
C="${XDG_RUNTIME_DIR:-/tmp}/float-keeper"; mkdir -p "$C"
sock="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"
SETTLE=0.6   # wait for the workspace slide animation to end before judging positions
TICK=2       # snapshot interval (seconds) so a manual drag is remembered before the next toggle

# jq: one line per floating window on a visible workspace: addr x y w h mx my mw mh visible_pct
LIST='(.mons) as $m | .cl[] | select(.floating and .mapped and (.hidden|not) and (.class != "") and (.workspace.id > 0))
  | . as $w | ($m[] | select(.id == $w.monitor)) as $o
  | select($o.activeWorkspace.id == $w.workspace.id)
  | ($o.width/$o.scale|floor) as $mw | ($o.height/$o.scale|floor) as $mh
  | ([0, ([$w.at[0]+$w.size[0], $o.x+$mw]|min) - ([$w.at[0], $o.x]|max)]|max) as $ix
  | ([0, ([$w.at[1]+$w.size[1], $o.y+$mh]|min) - ([$w.at[1], $o.y]|max)]|max) as $iy
  | [$w.address, $w.at[0], $w.at[1], $w.size[0], $w.size[1], $o.x, $o.y+$o.reserved[1], $mw, ($mh-$o.reserved[1]),
     (100*$ix*$iy/([1,$w.size[0]*$w.size[1]]|max)|floor)] | @tsv'
list() { jq -r --slurpfile mons <(hyprctl monitors -j) '{cl: ., mons: $mons[0]} | '"$LIST" <(hyprctl clients -j); }

place() { # addr x y w h
    hyprctl dispatch "hl.dsp.window.resize({ x = $4, y = $5, exact = true, window = \"address:$1\" })" >/dev/null 2>&1
    hyprctl dispatch "hl.dsp.window.move({ x = $2, y = $3, window = \"address:$1\" })" >/dev/null 2>&1
}
clamp() { # w h mx my mw mh x y -> echo "x y" with the window inside the monitor
    local w=$1 h=$2 mx=$3 my=$4 mw=$5 mh=$6 x=$7 y=$8
    (( x + w > mx + mw )) && x=$(( mx + mw - w )); (( x < mx )) && x=$mx
    (( y + h > my + mh )) && y=$(( my + mh - h )); (( y < my )) && y=$my
    echo "$x $y"
}
snapshot() { # remember windows that are really visible (>= 50%), forget closed ones
    local live; live=$(hyprctl clients -j | jq -r '.[].address')
    for f in "$C"/0x*; do [ -e "$f" ] && ! grep -qx "${f##*/}" <<<"$live" && rm -f "$f"; done
    list | while IFS=$'\t' read -r a x y w h mx my mw mh pct; do
        (( pct >= 50 )) && printf '%s %s %s %s\n' "$x" "$y" "$w" "$h" >"$C/$a"
    done
}
rescue() { # move floating windows that are (almost) off every monitor back on screen
    list | while IFS=$'\t' read -r a x y w h mx my mw mh pct; do
        (( pct >= 10 )) && continue
        local nx ny nw=$w nh=$h
        if [ -s "$C/$a" ]; then read -r nx ny nw nh <"$C/$a"; else nx=$(( mx + (mw - w) / 2 )); ny=$(( my + (mh - h) / 2 )); fi
        (( nw > mw )) && nw=$mw; (( nh > mh )) && nh=$mh
        read -r nx ny < <(clamp "$nw" "$nh" "$mx" "$my" "$mw" "$mh" "$nx" "$ny")
        place "$a" "$nx" "$ny" "$nw" "$nh"
    done
}
restore() { # $1 = address that just became floating: put it back where it was
    [ -s "$C/$1" ] || return 0
    local row; row=$(list | awk -F'\t' -v a="$1" '$1==a')
    [ -n "$row" ] || return 0
    IFS=$'\t' read -r a x y w h mx my mw mh pct <<<"$row"
    read -r nx ny nw nh <"$C/$1"
    (( nw > mw )) && nw=$mw; (( nh > mh )) && nh=$mh
    read -r nx ny < <(clamp "$nw" "$nh" "$mx" "$my" "$mw" "$mh" "$nx" "$ny")
    local dx=$(( x - nx )) dy=$(( y - ny )); dx=${dx#-}; dy=${dy#-}
    (( dx > 3 || dy > 3 || w != nw || h != nh )) && place "$1" "$nx" "$ny" "$nw" "$nh"; return 0
}

snapshot
pending=; restore_addr=
while :; do
    if [ -n "$pending" ]; then
        IFS= read -r -t "$SETTLE" line <&3; rc=$?
        if [ $rc -gt 128 ]; then   # quiet for SETTLE seconds: act now
            [ -n "$restore_addr" ] && restore "$restore_addr"
            rescue; snapshot; pending=; restore_addr=; continue
        fi
        [ $rc -eq 0 ] || break
    else
        IFS= read -r -t "$TICK" line <&3; rc=$?
        if [ $rc -gt 128 ]; then snapshot; continue; fi
        [ $rc -eq 0 ] || break
    fi
    case "$line" in
        changefloatingmode\>\>*)  v=${line#*>>}; a=0x${v%,*}; [ "${v#*,}" = 1 ] && restore_addr=$a; pending=1 ;;
        workspacev2\>\>*|focusedmonv2\>\>*|monitoraddedv2\>\>*|monitorremovedv2\>\>*|movewindowv2\>\>*|openwindow\>\>*) pending=1 ;;
    esac
done 3< <(socat -u "UNIX-CONNECT:$sock" -)
