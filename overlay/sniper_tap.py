# Zoom weapons: one tap = one zoom step. The game re-fires the secondary attack
# every 0.3 s while the button is held, so a slow tap jumped from zoom 1 to zoom 2.
# For scoped weapons the attack2 button is now sent only on the frame it is pressed.
p = "cs16-client/cl_dll/input.cpp"
s = open(p, newline="").read()
if "CS-Droid: zoom weapons" not in s:
    nl = "\r\n" if "\r\n" in s else "\n"
    a = "\tif (in_attack2.state & 3)\n\t{\n\t\tbits |= IN_ATTACK2;\n\t}\n".replace("\n", nl)
    assert s.count(a) == 1
    b = ("\tif (in_attack2.state & 3)\n\t{\n"
         "\t\t// CS-Droid: zoom weapons zoom once per tap, holding does not cycle the zoom\n"
         "\t\t// ids: 3 scout, 8 aug, 13 sg550, 18 awp, 24 g3sg1, 27 sg552\n"
         "\t\tconst int wid = HUD_GetWeapon();\n"
         "\t\tconst bool zoomer = ( wid == 3 || wid == 8 || wid == 13 || wid == 18 || wid == 24 || wid == 27 );\n"
         "\t\tif( !zoomer || ( in_attack2.state & 2 ))\n"
         "\t\t\tbits |= IN_ATTACK2;\n"
         "\t}\n").replace("\n", nl)
    open(p, "w", newline="").write(s.replace(a, b, 1))
print("sniper tap ok")
