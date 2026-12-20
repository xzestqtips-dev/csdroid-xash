set -e

# --- part 1: loader (prune empty model dirs, keep tempdecal.wad) ---
if grep -q tempdecal overlay/java/AssetLoaderActivity.java; then
  echo "loader fix already applied"
else
python3 - <<'PY'
p="overlay/java/AssetLoaderActivity.java"
s=open(p).read()
a='n.equals("screenshots") || KEEP.contains(n)) continue;'
b='if (d.isDirectory()) { prune(s, d); continue; }'
assert s.count(a)==1 and s.count(b)==1
s=s.replace(a,'n.equals("screenshots") || n.equals("tempdecal.wad") || KEEP.contains(n)) continue;')
s=s.replace(b,'if (d.isDirectory()) {\n\t\t\t\tprune(s, d);\n\t\t\t\tString[] left = d.list();\n\t\t\t\tif (!s.exists() && left != null && left.length == 0) d.delete();\n\t\t\t\tcontinue;\n\t\t\t}')
open(p,"w").write(s)
PY
fi

# --- part 2: crosshair (unscoped snipers + Very small size) ---
if grep -q "# 25. crosshair: snipers + very small" patch.sh; then
  echo "crosshair fix already applied"
else
cat >> patch.sh <<'PS'

# 25. crosshair: snipers + very small
C="$C" python3 - <<'PY'
import os,re
C=os.environ["C"]
def edit(p,pairs):
    s=open(p).read()
    orig=s
    for pat,rep,mk in pairs:
        if mk in orig:
            continue
        r=re.compile(pat)
        assert len(r.findall(s))==1,(p,pat[:40])
        s=r.sub(lambda m:rep.replace("\\g<0>",m.group(0)),s,1)
    open(p,"w").write(s)
edit(C+"/cl_dll/ammo.cpp",[
 (r'if \( weaponid == WEAPON_AWP\s*\|\|\s*weaponid == WEAPON_SCOUT\s*\|\|\s*weaponid == WEAPON_SG550\s*\|\|\s*weaponid == WEAPON_G3SG1 \)\s*return;',
  'if ( ( weaponid == WEAPON_AWP || weaponid == WEAPON_SCOUT || weaponid == WEAPON_SG550 || weaponid == WEAPON_G3SG1 ) && gHUD.m_iFOV <= 40 )\n\t\treturn;',
  'gHUD.m_iFOV <= 40'),
 (r'if\( size > 3 \)', 'if( size > 4 )', 'verysmall'),
 (r'else if\(\s*!stricmp\(\s*m_pClCrosshairSize->string,\s*"large"\s*\)\s*\)\s*\{\s*size = 3;\s*\}',
  '\\g<0>\n\telse if( !stricmp( m_pClCrosshairSize->string, "verysmall" ))\n\t{\n\t\tsize = 4;\n\t}', 'verysmall'),
 (r'case 3:\s*default:\s*m_iCrosshairScaleBase = 640;',
  'case 4:\n\t\tm_iCrosshairScaleBase = 3072;\n\t\tbreak;\n\tcase 3:\n\tdefault:\n\t\tm_iCrosshairScaleBase = 640;', 'verysmall'),
])
edit(C+"/3rdparty/mainui_cpp/menus/Crosshair.cpp",[
 (r'\{ "auto", "small", "medium", "large" \}', '{ "auto", "small", "medium", "large", "verysmall" }', 'verysmall'),
 (r'L\( "GameUI_Large" \) \}', 'L( "GameUI_Large" ), L( "Very small" ) }', 'verysmall'),
 (r'case 3:\s*length = 30;\s*break;', '\\g<0>\n\tcase 4:\n\t\tlength = 5;\n\t\tbreak;', 'verysmall'),
])
PY
grep -c "gHUD.m_iFOV <= 40" $C/cl_dll/ammo.cpp
grep -c verysmall $C/cl_dll/ammo.cpp $C/3rdparty/mainui_cpp/menus/Crosshair.cpp
PS
fi

git add -A && git commit -qm "loader: prune empty model dirs; crosshair: unscoped snipers + very small" && git push
