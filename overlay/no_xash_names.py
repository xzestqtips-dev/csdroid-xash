# Player-visible "Xash" text replaced by the app's own name. Cosmetic only: every edit is skipped
# with a warning if its anchor is missing, so it can never break a build.
# Left alone on purpose: the Credits screen (attribution of the engine authors), internal
# identifiers (class and library names, environment variables, file names).
import glob
import re

NAME = "Goldclient Mobile"
E = "xash3d-fwgs/"
C = "cs16-client/"


def edit(path, pairs, what):
    try:
        s = open(path, newline="").read()
    except OSError:
        print("WARN no_xash_names: %s missing (%s)" % (path, what))
        return
    done = 0
    for a, b in pairs:
        if b in s and a not in s:
            continue
        if s.count(a) != 1:
            print("WARN no_xash_names: anchor not found for %s in %s" % (what, path))
            continue
        s = s.replace(a, b, 1)
        done += 1
    if done:
        open(path, "w", newline="").write(s)
        print("ok", what)


# the engine's product name: window titles, version text in the console, the server version
# string, http user agent, crash text, generated config headers
edit(E + "engine/common/com_strings.h",
     [('#define XASH_ENGINE_NAME "Xash3D FWGS"', '#define XASH_ENGINE_NAME "%s"' % NAME)],
     "engine name")

# no "[Xash3D]" in front of your nickname on GoldSrc servers
edit(E + "engine/client/cl_main.c",
     [('CVAR_DEFINE_AUTO( cl_advertise_engine_in_name, "1",', 'CVAR_DEFINE_AUTO( cl_advertise_engine_in_name, "0",')],
     "nickname tag off")

# error / warning box titles
edit(E + "engine/common/system.c",
     [('Platform_MessageBox( "Xash Warning", text, true );', 'Platform_MessageBox( "%s Warning", text, true );' % NAME),
      ('Platform_MessageBox( "Xash Error", text, true );', 'Platform_MessageBox( "%s Error", text, true );' % NAME)],
     "message box titles")
edit(E + "engine/platform/posix/crash_posix.c",
     [('Platform_MessageBox( "Xash Error", crash_message, false );', 'Platform_MessageBox( "%s Error", crash_message, false );' % NAME)],
     "crash box title")
edit(E + "engine/common/host.c",
     [('Sys_Warn( "Xash3D: missing game library\\n"', 'Sys_Warn( "%s: missing game library\\n"' % NAME)],
     "missing library text")

# Android: the app name in every language (only the default one was set before), and the engine
# name inside the launcher's own texts (crash dialog, update message)
for p in glob.glob(E + "android/app/src/main/res/values*/strings.xml"):
    s = open(p, encoding="utf-8").read()
    t = re.sub(r'(<string name="app_name" translatable="false">)[^<]*(</string>)', r"\g<1>%s\g<2>" % NAME, s)
    t = t.replace("Xash3D FWGS", NAME)
    if t != s:
        open(p, "w", encoding="utf-8").write(t)
        print("ok app_name/texts", p)

# server browser: protocol labels
edit(C + "3rdparty/mainui_cpp/menus/ServerBrowser.cpp",
     [('\t\t"Xash3D 49",\n', '\t\t"Goldclient 49",\n'),
      ('filterProtocol.AddItem( "Xash3D 49", \'1\' );', 'filterProtocol.AddItem( "Goldclient 49", \'1\' );')],
     "server browser protocol labels")

# client: version-check and sniper scope messages
edit(C + "cl_dll/cdll_int.cpp",
     [('gRenderAPI.Host_Error("Xash3D FWGS version check failed!\\nPlease update your Xash3D FWGS!\\n");',
       'gRenderAPI.Host_Error("Version check failed!\\nPlease update %s!\\n");' % NAME),
      ('gRenderAPI.Host_Error("Xash3D Android version check failed!\\nPlease update your Xash3D Android!\\n");',
       'gRenderAPI.Host_Error("Version check failed!\\nPlease update %s!\\n");' % NAME)],
     "client version messages")
edit(C + "cl_dll/hud/sniperscope.cpp",
     [('ConsolePrint("^3No Xash Found Warning^7: CHudSniperScope is disabled!\\n");',
       'ConsolePrint("^3Warning^7: CHudSniperScope is disabled!\\n");')],
     "sniper scope warning")
