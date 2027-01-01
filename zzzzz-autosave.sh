#!/bin/bash
# CS-Droid: save settings while the player is still in a menu or the console.
# The save on focus loss alone can be missed, because Android may stop the game
# thread first and then kill the app.
set -e
python3 - <<'PY'
p = "xash3d-fwgs/engine/client/cl_main.c"
s = open(p).read()
if "CSD_AutoSave" not in s:
    head = "void Host_ClientFrame( void )\n{\n"
    gate = "\tif( !cls.initialized ) return;\n"
    assert s.count(head) == 1 and s.count(head + "\t// if client is not active, do nothing\n" + gate) == 1
    func = r'''static void CSD_AutoSave( void )
{
	static double next;
	static qboolean was_open;
	qboolean open = cls.key_dest == key_menu || cls.key_dest == key_console; // not chat
	qboolean closed = was_open && !open;

	was_open = open;

	// wait after startup, so that defaults never replace a config not loaded yet
	if( next == 0.0 )
		next = host.realtime + 5.0;

	// every 10 seconds in a menu or the console, and once on leaving it
	if( host.status == HOST_SHUTDOWN || ( !closed && ( !open || host.realtime < next )))
		return;

	next = host.realtime + 10.0;
	Host_WriteConfig();
	Host_WriteVideoConfig();
	Host_WriteOpenGLConfig();
	Touch_WriteConfig();
}

'''
    old = head + "\t// if client is not active, do nothing\n" + gate
    s = s.replace(old, func + old + "\tCSD_AutoSave();\n", 1)
    open(p, "w").write(s)
print("autosave added")
PY
