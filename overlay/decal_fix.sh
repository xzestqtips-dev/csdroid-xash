#!/bin/bash
# Decal flicker fix (separate from patch.sh). Run from the directory that holds xash3d-fwgs/
# (after patch.sh). Bullet holes/blood z-fight with the wall on phone GPUs because the stock
# decal depth offset (-1, -2) is too small. This uses a stronger offset (-2, -6 at the default
# gl_polyoffset 2; still scales with the cvar, and gl_polyoffset 0 still disables it).
python3 - <<'PY'
old="GL_PushPolygonOffset( -1.0f, -gl_polyoffset.value );"
new="GL_PushPolygonOffset( -2.0f, -( gl_polyoffset.value * 3.0f )); // CS-Droid: stronger decal offset"
for p in ("xash3d-fwgs/ref/gl/gl_decals.c","xash3d-fwgs/ref/gl/gl_rsurf.c"):
    s=open(p).read()
    if old in s:
        s=s.replace(old,new)
        open(p,"w").write(s)
PY
grep -c "stronger decal offset" xash3d-fwgs/ref/gl/gl_decals.c xash3d-fwgs/ref/gl/gl_rsurf.c
