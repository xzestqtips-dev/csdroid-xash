# load effect sprites at map start, so the first shot or hit doesn't stall on them
p = "cs16-client/cl_dll/hud.cpp"
s = open(p, errors="surrogateescape").read()
anchor = 'm_hGasPuff = SPR_Load("sprites/gas_puff_01.spr");'
if "csdFx" not in s:
    names = ["muzzleflash", "muzzleflash1", "muzzleflash2", "muzzleflash3", "smoke", "hotglow"]
    for base, n in (("wall_puff", 4), ("rifle_smoke", 3), ("pistol_smoke", 2), ("black_smoke", 4)):
        names += [base + str(i) for i in range(1, n + 1)]
    items = ",\n".join('\t\t"sprites/%s.spr"' % x for x in names)
    code = ('\n\n\t// CS-Droid: preload effect sprites\n'
            '\tstatic const char *const csdFx[] = {\n' + items + '\n\t};\n'
            '\tfor( const char *name : csdFx )\n'
            '\t\tgEngfuncs.CL_LoadModel( name, NULL );')
    assert s.count(anchor) == 1
    open(p, "w", errors="surrogateescape").write(s.replace(anchor, anchor + code, 1))
print("preload fx ok")
