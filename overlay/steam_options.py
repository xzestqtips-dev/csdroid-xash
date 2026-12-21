# Steam-style tabbed Options window. Run after steam_menu.py.
import shutil

M = "cs16-client/3rdparty/mainui_cpp/"
shutil.copy("overlay/menu/CsdOptions.cpp", M + "menus/CsdOptions.cpp")

p = M + "menus/Main.cpp"
s = open(p).read()
if "UI_CsdOptions_Menu" not in s:
    a = "configuration.onReleased = UI_Options_Menu;"
    assert s.count(a) == 1
    s = s.replace(a, "configuration.onReleased = UI_CsdOptions_Menu;")
    a = "class CCsdItem : public CMenuAction"
    assert s.count(a) == 1
    s = s.replace(a, "void UI_CsdOptions_Menu( void );\n\n" + a)
    open(p, "w").write(s)
