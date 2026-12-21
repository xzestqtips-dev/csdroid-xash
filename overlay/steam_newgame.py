# Steam-style "New Game": adds the tabbed Create Server window and points the
# main menu at it. Run after steam_menu.py.
import shutil

M = "cs16-client/3rdparty/mainui_cpp/"
shutil.copy("overlay/menu/CsdNewGame.cpp", M + "menus/CsdNewGame.cpp")

p = M + "menus/Main.cpp"
s = open(p).read()
if "UI_CsdNewGame_Menu" not in s:
    a = "newGame.onReleased = UI_CreateGame_Menu;"
    assert s.count(a) == 1
    s = s.replace(a, "newGame.onReleased = UI_CsdNewGame_Menu;")
    a = "class CCsdItem : public CMenuAction"
    assert s.count(a) == 1
    s = s.replace(a, "void UI_CsdNewGame_Menu( void );\n\n" + a)
    open(p, "w").write(s)
