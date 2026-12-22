# Faster sniper scope zoom (AWP, Scout, G3SG1, SG550).
#  - time before the next zoom toggle after a zoom: 0.3 s -> 0.05 s (about 3 frames; 0 would flip levels every frame while held)
#  - time zoom stays locked after a shot (AWP, Scout): 1.0 s -> 0 (instant)
# Applied to the server (ReGameDLL) and to the client copy used for weapon prediction,
# so the two stay in sync. Run from the directory that holds cs16-client/.
import re, os

C = "cs16-client"
dirs = [C + "/3rdparty/ReGameDLL_CS/regamedll/dlls/wpn_shared", C + "/dlls/wpn_shared"]
changed = 0
for d in dirs:
    assert os.path.isdir(d), d
    for w in ("awp", "scout", "g3sg1", "sg550"):
        p = "%s/wpn_%s.cpp" % (d, w)
        s = open(p).read()
        if "CS-Droid: fast zoom" in s:
            continue
        n = 0
        # toggle delay (the SecondaryAttack one)
        s, k = re.subn(r"(m_flNextSecondaryAttack\s*=\s*UTIL_WeaponTimeBase\(\)\s*\+\s*)0\.3f?;",
                       r"\g<1>0.05f; // CS-Droid: fast zoom", s)
        n += k
        # lock after a shot (AWP, Scout)
        s, k = re.subn(r"(m_flNextSecondaryAttack\s*=\s*UTIL_WeaponTimeBase\(\)\s*\+\s*)1\.0f;",
                       r"\g<1>0.0f; // CS-Droid: fast zoom", s)
        n += k
        assert n >= 1, p
        open(p, "w").write(s)
        changed += 1
print("sniper zoom ok (%d files)" % changed)
