# Custom resolution the old Xash3D way: give the Android surface a fixed size and
# let Android scale it, so picture and HUD are stretched by Android.
# Touches are already divided by the on-screen view size (csdTouchSurface).
import re
p = "xash3d-fwgs/android/app/src/main/java/su/xash/engine/XashActivity.java"
s = open(p).read()

s, a = re.subn(r"// stretch mode: the surface stays at native size[^\n]*",
               "mSurface.getHolder().setFixedSize(fw, fh);", s)
# no -csdw/-csdh (engine-side stretch); keep touch_native_aspect, so button size
# and place stay as on the native screen at every resolution
s, b = re.subn(r'argv \+= " \+set touch_native_aspect " \+ na \+ " -csdw " \+ cfw \+ " -csdh " \+ cfh;',
               'argv += " +set touch_native_aspect " + na;', s)
if a != 1 or b != 1:
    raise SystemExit("xash-res: anchors not found (%d, %d)" % (a, b))
open(p, "w").write(s)
print("ok xash res")
