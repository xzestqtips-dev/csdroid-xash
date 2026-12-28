# Literal retail CS 1.6 defaults (Steam build 8684, dumped from the game's own "factory reset" config).
# Changes the default value in the cvar's definition, so fresh installs start exactly like CS 1.6.
# Saved settings still win: on an existing install type "exec reset_cs16.cfg" once.
# Kept on purpose (not retail): gl_polyoffset (decal flicker fix on phones), cl_showfps (FPS counter).
import glob, os, re

DEFAULTS = """
_cl_autowepswitch 1
bgmvolume 1
bottomcolor 6
brightness 1
cl_allowdownload 1
cl_allowupload 1
cl_anglespeedkey 0.67
cl_backspeed 400
cl_bob 0.01
cl_bobcycle 0.8
cl_bobup 0.5
cl_cmdbackup 2
cl_cmdrate 101
cl_corpsestay 600
cl_crosshair_color 50 250 50
cl_crosshair_size auto
cl_crosshair_translucent 1
cl_dlmax 512
cl_download_ingame 1
cl_dynamiccrosshair 1
cl_fixtimerate 7.5
cl_forwardspeed 400
cl_himodels 0
cl_idealpitchscale 0.8
cl_lc 1
cl_lw 1
cl_min_ct 2
cl_min_t 1
cl_minmodels 0
cl_movespeedkey 0.52
cl_nosmooth 0
cl_observercrosshair 1
cl_pitchdown 89
cl_pitchspeed 225
cl_pitchup 89
cl_radartype 0
cl_resend 6.0
cl_righthand 1
cl_sidespeed 400
cl_smoothtime 0.1
cl_timeout 60
cl_updaterate 101
cl_upspeed 320
cl_vsmoothing 0.05
cl_weather 1
cl_yawspeed 210
con_color 255 180 30
con_notifytime 4
default_fov 90
ex_interp 0.02
fps_max 100
gamma 2.5
gl_vsync 0
hud_centerid 0
hud_deathnotice_time 6
hud_draw 1
hud_fastswitch 0
hud_saytext_time 5
joystick 0
lightgamma 2.5
lookspring 0
lookstrafe 0
m_filter 0
m_forward 1
m_pitch 0.022
m_rawinput 0
m_side 0.8
m_yaw 0.022
max_shells 120
max_smokepuffs 120
model gordon
MP3Volume 0.8
mp_decals 300
name Player
net_graph 0
net_graphpos 1
net_graphwidth 150
net_scale 5
r_decals 300
r_detailtextures 0
rate 100000
scr_centertime 2
sensitivity 3
suitvolume 0.25
sv_aim 0
texgamma 2
topcolor 30
v_centermove 0.15
v_centerspeed 500
viewsize 120
violence_ablood 1
violence_agibs 1
violence_hblood 1
violence_hgibs 1
voice_avggain 0.5
voice_dsound 1
voice_enable 1
voice_fadeouttime 0.1
voice_forcemicrecord 1
voice_loopback 0
voice_maxgain 5
voice_modenable 1
voice_overdrive 2
voice_overdrivefadetime 0.4
voice_scale 0.75
volume 0.8
zoom_sensitivity_ratio 1.2
"""

table = {}
for line in DEFAULTS.strip().splitlines():
    name, val = line.split(None, 1)
    table[name.lower()] = (name, val.strip())

roots = [("xash3d-fwgs/engine", ".c"), ("xash3d-fwgs/ref", ".c"),
         ("cs16-client/cl_dll", ".cpp"), ("cs16-client/3rdparty/mainui_cpp", ".cpp")]
files = []
for r, ext in roots:
    for dp, _, fn in os.walk(r):
        files += [os.path.join(dp, f) for f in fn if f.endswith(ext)]

Q = '"([^"]*)"'
pats = [
    # CVAR_DEFINE_AUTO( var, "default", ...) - the cvar is named like the variable
    (re.compile(r'(CVAR_DEFINE_AUTO\(\s*)(\w+)(\s*,\s*)' + Q), "auto"),
    # CVAR_DEFINE( var, "name", "default", ...)
    (re.compile(r'(CVAR_DEFINE\(\s*\w+\s*,\s*)' + Q + r'(\s*,\s*)' + Q), "def"),
    # Cvar_Get / CVAR_CREATE / pfnRegisterVariable / CvarRegister ( "name", "default", ...)
    (re.compile(r'((?:Cvar_Get|CVAR_CREATE|pfnRegisterVariable|CvarRegister|CVAR_REGISTER)\s*\(\s*)' + Q + r'(\s*,\s*)' + Q), "get"),
]

changed, seen = {}, set()
for f in files:
    src = open(f, errors="surrogateescape").read()
    out = src
    for rx, kind in pats:
        def fix(m):
            if kind == "auto":
                name, cur = m.group(2), m.group(4)
                key = name.lower()
                pre = m.group(1) + m.group(2) + m.group(3)
            else:
                name, cur = m.group(2), m.group(4)
                key = name.lower()
                pre = None
            if key not in table:
                return m.group(0)
            seen.add(key)
            want = table[key][1]
            try:
                if float(cur) == float(want):
                    return m.group(0)
            except ValueError:
                pass
            if cur == want:
                return m.group(0)
            changed.setdefault(table[key][0], []).append((cur, want, os.path.basename(f)))
            if kind == "auto":
                return pre + '"' + want + '"'
            return m.group(1) + '"' + name + '"' + m.group(3) + '"' + want + '"'
        out = rx.sub(fix, out)
    if out != src:
        open(f, "w", errors="surrogateescape").write(out)

for n in sorted(changed):
    for cur, want, fn in changed[n]:
        print("retail default: %s %s -> %s (%s)" % (n, cur, want, fn))
missing = sorted(table[k][0] for k in table if k not in seen)
print("not defined in this build's sources (left as is): " + " ".join(missing))
print("retail defaults: %d changed, %d already retail or untouched, %d not found in this build" % (
    len(changed), len(seen) - len(changed), len(table) - len(seen)))

# the same values as a config file, to reset an existing install: exec reset_cs16.cfg
A = "xash3d-fwgs/android/app/src/main/assets"
if os.path.isdir(A):
    os.makedirs(A + "/valve", exist_ok=True)
    with open(A + "/valve/reset_cs16.cfg", "w") as o:
        o.write("// Counter-Strike 1.6 retail defaults (Steam build 8684). Type: exec reset_cs16.cfg\n")
        for name, val in sorted(table.values(), key=lambda t: t[0].lower()):
            o.write('%s "%s"\n' % (name, val))
        o.write('echo "CS 1.6 default settings restored"\n')
