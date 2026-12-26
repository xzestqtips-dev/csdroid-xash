# Spectator bars, menus and their tap areas at 75% size.
import re
p = "cs16-client/cl_dll/hud/spectator_gui.cpp"
s = open(p, errors="surrogateescape").read()
if "SpecY" not in s:
    old = "static int SpecK( float v ) { return (int)( v * ScreenHeight / 480.0f ); }\n"
    if s.count(old) != 1:
        raise SystemExit("spec-small: anchor not found")
    # y positions: top half hangs from the top edge, bottom half from the bottom edge
    s = s.replace(old, "static int SpecK( float v ) { return (int)( v * 0.75f * ScreenHeight / 480.0f ); }\n"
        "static int SpecY( float y ) { return y < 240.0f ? SpecK(y) : ScreenHeight - SpecK( 480.0f - y ); }\n")
    n = 0
    for a, b in ((r"SpecK\( (413|443|454|y) \)", r"SpecY( \1 )"),
                 (r"SpecK\( y \)", r"SpecY( y )"),
                 (r"SpecK\( \(y\) \+ \(h\) \)", r"SpecY( (y) + (h) )")):
        s, k = re.subn(a, b, s)
        n += k
    # the top bar must still hold two lines of text
    s = s.replace("ScreenWidth - startpos, SpecK( 66 )",
                  "ScreenWidth - startpos, max( SpecK( 66 ), SpecK( 16 ) + gHUD.GetCharHeight() * 2 )")
    print("spec-small: %d positions" % n)
    open(p, "w", errors="surrogateescape").write(s)
print("ok spec small")
