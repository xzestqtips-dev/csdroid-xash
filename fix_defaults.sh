set -e
python3 - <<'PY'
p="overlay/java/AssetLoaderActivity.java"
s=open(p).read()
def rep(a,b):
    global s
    assert a in s, a[:50]
    s=s.replace(a,b,1)
rep(" +set gl_fbo_nearest 1","")
rep("\t\t\tFile marker = new File(base, \".assets_stamp\");",
"\t\t\t// one-time: drop old saved video settings so the new defaults apply\n\t\t\tFile dv = new File(base, \".defaults_v1\");\n\t\t\tif (!dv.exists()) {\n\t\t\t\tfor (String r : ROOTS) new File(new File(base, r), \"opengl.cfg\").delete();\n\t\t\t\twriteText(dv, \"1\");\n\t\t\t}\n\t\t\tFile marker = new File(base, \".assets_stamp\");")
open(p,"w").write(s)
PY
cat >> patch.sh <<'PS'

# default: smooth scaling (no blocky pixels); texture defaults stay at engine stock
sed -i 's/gl_fbo_nearest, "1"/gl_fbo_nearest, "0"/' xash3d-fwgs/ref/gl/gl_opengl.c
grep -c 'gl_fbo_nearest, "0"' xash3d-fwgs/ref/gl/gl_opengl.c
PS
git add -A && git commit -qm "permanent video defaults" && git push
