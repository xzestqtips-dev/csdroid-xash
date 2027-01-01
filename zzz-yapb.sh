#!/usr/bin/env bash
# CS-Droid: bots are YaPB instead of the game library's ZBot.
# cs16-client already builds libyapb_android_<arch>.so; the loader starts it with "-dll @yapb"
# and it loads ReGameDLL (libcs_android_<arch>.so) itself. Here: its configs, graphs and defaults.
set -euo pipefail
A=xash3d-fwgs/android/app/src/main/assets/cstrike/addons/yapb
Y=cs16-client/3rdparty/yapb

mkdir -p $A
cp -r $Y/cfg/addons/yapb/. $A/
# bot waypoints for the official maps (other maps are analyzed on the phone when first played)
python3 cs16-client/scripts/yapb_graph_dl.py $A/data/graph
ls $A/data/graph/de_dust2.graph >/dev/null

python3 - <<'PY'
import re
A = "xash3d-fwgs/android/app/src/main/assets/cstrike/addons/yapb/conf/yapb.cfg"
Y = "cs16-client/3rdparty/yapb/"

def sub(p, a, b):
    s = open(p).read()
    if b in s and a not in s:
        return
    if s.count(a) != 1:
        raise SystemExit("yapb: anchor not found in %s: %r" % (p, a[:60]))
    open(p, "w").write(s.replace(a, b, 1))

# YaPB runs yapb.cfg after autoexec.cfg; leave these out so your own settings stick
s = open(A).read()
s, n = re.subn(r"(?m)^yb_(quota|quota_mode|difficulty|join_team|join_after_player|chat|radio_mode|name_prefix|restricted_weapons) .*\n", "", s)
if n < 7:
    raise SystemExit("yapb: only %d menu settings found in yapb.cfg" % n)
open(A, "w").write(s)

# default Normal (2), as before
sub(Y + "inc/cvars.h", '.name = "difficulty",\n    .value = "3",', '.name = "difficulty",\n    .value = "2",')
PY
echo "ok yapb"
