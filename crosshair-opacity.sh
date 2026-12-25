#!/bin/bash
# Crosshair opacity (separate patch). Run from the directory holding cs16-client/, after patch.sh.
#   cl_crosshair_alpha 0..1  (default 1, saved) scales the opacity of the crosshair. It applies to
#   the normal dynamic crosshair and to the custom one (xhair_enable 1).
python3 - <<'PY'
p = "cs16-client/cl_dll/ammo.cpp"
s = open(p).read()
if "cl_crosshair_alpha" in s:
    raise SystemExit(0)
def need(a, n=1):
    if s.count(a) != n:
        print("WARN crosshair-opacity: skipped (anchor not found: %s, found %d)" % (a[:50], s.count(a)))
        raise SystemExit(0)
a = "int CHudAmmo::Init(void)\n"
need(a)
s = s.replace(a, "// CS-Droid: crosshair opacity multiplier (cl_crosshair_alpha, 0..1)\n"
    "static float CSD_XhairAlpha( void )\n{\n"
    "\tstatic cvar_t *c = gEngfuncs.pfnGetCvarPointer( \"cl_crosshair_alpha\" );\n"
    "\treturn c ? bound( 0.0f, c->value, 1.0f ) : 1.0f;\n}\n\n" + a, 1)
a = '\txhair_color = CVAR_CREATE( "xhair_color", "0 255 0 255", FCVAR_ARCHIVE );\n'
need(a)
s = s.replace(a, a + '\tCVAR_CREATE( "cl_crosshair_alpha", "1", FCVAR_ARCHIVE );\n', 1)
a = "\t\tcolor[3] = bound( 0, color[3], 255 );\n"
need(a)
s = s.replace(a, "\t\tcolor[3] = (int)( bound( 0, color[3], 255 ) * CSD_XhairAlpha() );\n", 1)
a = "\t\talpha = bound( 0, alpha, 255 );\n"
need(a)
s = s.replace(a, "\t\talpha = (int)( bound( 0, alpha, 255 ) * CSD_XhairAlpha() );\n", 1)
a = "m_R, m_G, m_B, m_iAlpha );"
need(a, 8)
s = s.replace(a, "m_R, m_G, m_B, (int)( m_iAlpha * CSD_XhairAlpha() ));")
open(p, "w").write(s)
print("ok crosshair opacity")
PY
