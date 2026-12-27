#!/bin/bash
# Automatic overviews on servers you JOIN too (auto-overview used to run only when you host).
# New setting csd_auto_overview_join (default 1, saved). Needs csd_auto_overview 1 as before.
# Run from the directory holding xash3d-fwgs/, after viewmodel-feel.sh.
python3 - <<'PY'
p = "xash3d-fwgs/engine/client/cl_main.c"
s = open(p, errors="surrogateescape").read()
if "csd_auto_overview_join" in s:
    raise SystemExit(0)

def need(a):
    if s.count(a) != 1:
        print("WARN overview-join: skipped (anchor not found: %s)" % a[:60]); raise SystemExit(0)

a = 'static CVAR_DEFINE_AUTO( csd_auto_overview, "1", FCVAR_ARCHIVE, "make missing radar overviews" );\n'
need(a)
s = s.replace(a, a + 'static CVAR_DEFINE_AUTO( csd_auto_overview_join, "1", FCVAR_ARCHIVE, "also make missing overviews on servers you join" );\n', 1)

b = "cls.demoplayback || !SV_Active() || cls.key_dest != key_game"
need(b)
s = s.replace(b, "cls.demoplayback || ( !SV_Active() && !csd_auto_overview_join.value ) || cls.key_dest != key_game", 1)

c = "\tCvar_RegisterVariable( &csd_auto_overview );\n"
need(c)
s = s.replace(c, c + "\tCvar_RegisterVariable( &csd_auto_overview_join );\n", 1)
open(p, "w", errors="surrogateescape").write(s)
print("overview join ok")
PY
