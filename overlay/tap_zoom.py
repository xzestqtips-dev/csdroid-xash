# Sniper scope zoom changes once per tap instead of repeating while the button is held
# (AWP, Scout, G3SG1, SG550). Needs a fresh press of the secondary attack button, on the
# server (ReGameDLL) and on the client copy used for weapon prediction. Run from the
# directory that holds cs16-client/.
import re, os

C = "cs16-client"
dirs = [C + "/3rdparty/ReGameDLL_CS/regamedll/dlls/wpn_shared", C + "/dlls/wpn_shared"]
pat = re.compile(r"(void C\w+::SecondaryAttack\s*\((?:void)?\)\s*\r?\n\{)")
changed = 0
for d in dirs:
    assert os.path.isdir(d), d
    for w in ("awp", "scout", "g3sg1", "sg550"):
        p = "%s/wpn_%s.cpp" % (d, w)
        s = open(p, newline="").read()
        if "CS-Droid: tap zoom" in s:
            continue
        nl = "\r\n" if "\r\n" in s else "\n"
        s, k = pat.subn(lambda m: m.group(1) + nl + "\tif (!(m_pPlayer->m_afButtonPressed & IN_ATTACK2)) return; // CS-Droid: tap zoom", s)
        assert k == 1, p
        open(p, "w", newline="").write(s)
        changed += 1
print("tap zoom ok (%d files)" % changed)
