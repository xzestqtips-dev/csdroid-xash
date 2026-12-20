set -e
python3 - <<'PY'
p="overlay/java/AssetLoaderActivity.java"
s=open(p).read()
def rep(a,b):
    global s
    assert a in s, a[:50]
    s=s.replace(a,b,1)
rep("return new String(in.readAllBytes()).trim();",
 "java.io.ByteArrayOutputStream bo = new java.io.ByteArrayOutputStream();\n\t\t\tbyte[] b = new byte[4096]; int n;\n\t\t\twhile ((n = in.read(b)) > 0) bo.write(b, 0, n);\n\t\t\treturn new String(bo.toByteArray()).trim();")
rep("\t\treturn total;\n\t}\n\n\t/** Copy new/changed",
 "\t\tdst.setLastModified(1000L);\n\t\treturn total;\n\t}\n\n\t/** Copy new/changed")
rep("try { copyFile(k, d); } catch (Exception ignored) {}",
 "try { copyFile(k, d); } catch (Exception e) { android.util.Log.e(\"csdroid\", \"import failed: \" + k, e); ui.post(() -> { curDetails = \"Import failed: \" + n; refresh(); }); }")
open(p,"w").write(s)
p=".github/workflows/build.yml"
s=open(p).read()
rep("git clone --depth 1 https://github.com/FWGS/xash3d-fwgs\n",
 "git init -q xash3d-fwgs && git -C xash3d-fwgs remote add origin https://github.com/FWGS/xash3d-fwgs && git -C xash3d-fwgs fetch --depth 1 origin 5c0b95ca825d4aec0facf64828c47f5e5ac95249 && git -C xash3d-fwgs checkout -q FETCH_HEAD\n")
rep("git clone --depth 1 --recurse-submodules --shallow-submodules --jobs 8 https://github.com/FWGS/cs16-client",
 "git init -q cs16-client && git -C cs16-client remote add origin https://github.com/FWGS/cs16-client && git -C cs16-client fetch --depth 1 origin 95d69f01dfb117605fe0d5e002f592247bf0875f && git -C cs16-client checkout -q FETCH_HEAD && git -C cs16-client submodule update --init --depth 1 --recursive --jobs 8")
open(p,"w").write(s)
PY
git add -A && git commit -qm "fix loader, pin upstream" && git push
