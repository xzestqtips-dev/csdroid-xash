#!/bin/bash
# Menu fonts (separate patch). Run from the directory holding cs16-client/, after patch.sh.
# The menu asks for the font "Trebuchet MS", which the engine maps to Fira Sans. Map it to the bundled
# CS 1.6 fonts instead: Tahoma for normal text, Verdana Bold for the bold menu font (weight 700+).
python3 - <<'PY'
p = "cs16-client/3rdparty/mainui_cpp/font/FontManager.cpp"
s = open(p).read()
if "CS-Droid: menu fonts" in s:
    raise SystemExit(0)
a = '\tif( !strcmp( name, "Trebuchet MS" ))\n\t{\n\t\tQ_strncpy( dataFile, "gfx/fonts/FiraSans-Regular.ttf", dataFileChars );\n\t\treturn true;\n\t}\n'
if s.count(a) != 1:
    print("WARN menu-fonts: skipped (anchor not found)")
    raise SystemExit(0)
b = ('\tif( !strcmp( name, "Trebuchet MS" ))\n\t{\n'
     '\t\t// CS-Droid: menu fonts - Tahoma, and Verdana Bold for the bold menu font\n'
     '\t\tQ_strncpy( dataFile, weight >= 700 ? "gfx/fonts/verdanab.ttf" : "gfx/fonts/tahoma.ttf", dataFileChars );\n'
     '\t\treturn true;\n\t}\n')
open(p, "w").write(s.replace(a, b, 1))
print("ok menu fonts")
PY

python3 overlay/scoreboard_names.py
