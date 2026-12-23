# Missed taps near the screen edges: Android's back-swipe gesture swallows touches that
# start at the left/right edge, and touch buttons now reach the edges (touch_safearea 0).
# Ask Android to leave the whole game view to the game (Android 10+; the system limits
# how much it honours per edge, and the bottom home gesture cannot be excluded).
p = "xash3d-fwgs/android/app/src/main/java/su/xash/engine/XashActivity.java"
s = open(p).read()
if "setSystemGestureExclusionRects" not in s:
    a = ("\t\t\tmSurface.addOnLayoutChangeListener((view, l, t, r, b, ol, ot, or, ob) ->\n"
         "\t\t\t\tupdateWindowInsets(view, view.getRootWindowInsets()));\n")
    assert s.count(a) == 1
    b = ("\t\t\tmSurface.addOnLayoutChangeListener((view, l, t, r, b, ol, ot, or, ob) -> {\n"
         "\t\t\t\tupdateWindowInsets(view, view.getRootWindowInsets());\n"
         "\t\t\t\tif (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && r - l > 0 && b - t > 0)\n"
         "\t\t\t\t\tview.setSystemGestureExclusionRects(java.util.Collections.singletonList(new android.graphics.Rect(0, 0, r - l, b - t)));\n"
         "\t\t\t});\n")
    s = s.replace(a, b, 1)
    open(p, "w").write(s)
print("gesture exclusion ok")
