#!/usr/bin/env bash
# Pack the app's own extras (touch UI, gfx, fonts, radio sounds) into ONE compressed file:
# assets/valve/extras.pk3. The loader copies it with the other game files and the engine
# mounts every .pk3 it finds in a game folder, so no engine change is needed.
# Run this LAST in patch.sh: later steps that edit these folders would no longer find them.
# Game data (valve/cstrike) and the small root config files are left alone.
set -euo pipefail
A=xash3d-fwgs/android/app/src/main/assets
python3 - "$A" <<'PY'
import os, sys, zipfile
A = sys.argv[1]
DIRS = ["gfx", "sound", "touch", "touch_default", "touch_presets"]
out = os.path.join(A, "valve", "extras.pk3")
os.makedirs(os.path.dirname(out), exist_ok=True)
n = 0
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for d in DIRS:
        base = os.path.join(A, d)
        if not os.path.isdir(base):
            continue
        for root, _, files in os.walk(base):
            for f in sorted(files):
                p = os.path.join(root, f)
                rel = os.path.relpath(p, A).replace(os.sep, "/")
                zi = zipfile.ZipInfo(rel, (2020, 1, 1, 0, 0, 0))
                zi.compress_type = zipfile.ZIP_DEFLATED
                zi.external_attr = 0o644 << 16
                with open(p, "rb") as fh:
                    z.writestr(zi, fh.read(), compresslevel=9)
                n += 1
if n == 0:
    sys.exit("nothing to bundle")
import shutil
for d in DIRS:
    shutil.rmtree(os.path.join(A, d), ignore_errors=True)
print("bundled %d files into %s (%.1f MB)" % (n, out, os.path.getsize(out) / 1e6))
PY
