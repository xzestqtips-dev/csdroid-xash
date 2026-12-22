# remove the "Xash3D ..." version text that the console draws in its corner
p = "xash3d-fwgs/engine/client/console.c"
s = open(p).read()
if "CS-Droid: no console banner" not in s:
    a = "\tCon_DrawStringLen( curbuild, &stringLen, &charH );\n\n\tstart = safe.right - stringLen;"
    assert s.count(a) == 1
    s = s.replace(a,
        "\tCon_DrawStringLen( curbuild, &stringLen, &charH );\n\n"
        "\tstart = safe.right - stringLen;\n"
        "\tcurbuild[0] = 0; // CS-Droid: no console banner", 1)
    open(p, "w").write(s)
print("console banner removed")
