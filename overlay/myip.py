# LAN connecting, easier:
#  1. console command "myip": lists this device's network addresses and the command a friend types
# to join, e.g. "connect 192.168.43.1:27015", and copies the best one to the clipboard.
# Reads the addresses straight from the network interfaces, so it also works on a phone hotspot
# or wifi with no internet.
#  2. Android multicast lock held while the game runs: without it Android can silently drop the
#     broadcast packets the LAN server list (and a host answering it) rely on, so friends' games
#     show up in the list instead of an empty list. Needs the CHANGE_WIFI_MULTICAST_STATE
#     permission (a normal permission, no prompt).
E = "xash3d-fwgs/"
p = E + "engine/common/net_ws.c"
s = open(p).read()


def rep(a, b):
    global s
    assert s.count(a) == 1, (a[:70], s.count(a))
    s = s.replace(a, b, 1)


if "NET_MyIP_f" not in s:
    rep('#include "server.h" // sv_cheats\n', '''#include "server.h" // sv_cheats
#include "platform/platform.h" // Platform_SetClipboardText

#if XASH_POSIX
#include <sys/ioctl.h>
#include <net/if.h>
#include <arpa/inet.h>
#if XASH_ANDROID
#include <linux/sockios.h>
#endif
#endif
''')

    rep("void NET_Init( void )\n{\n", r'''/*
=================
NET_MyIP_f

CS-Droid: show this device's addresses so friends know what to connect to
=================
*/
static void NET_MyIP_f( void )
{
#if XASH_POSIX
	struct ifreq reqs[16];
	struct ifconf ifc;
	char best[128] = "";
	int bestscore = 0, found = 0;
	const char *port = Cvar_VariableString( "hostport" );
	int sock = socket( AF_INET, SOCK_DGRAM, 0 );

	if( !port[0] || !Q_strcmp( port, "0" ))
		port = "27015";

	if( sock >= 0 )
	{
		memset( &ifc, 0, sizeof( ifc ));
		ifc.ifc_len = sizeof( reqs );
		ifc.ifc_req = reqs;

		if( ioctl( sock, SIOCGIFCONF, &ifc ) >= 0 )
		{
			int count = ifc.ifc_len / (int)sizeof( struct ifreq );

			Con_Printf( "Your addresses (the game port is %s):\n", port );

			for( int i = 0; i < count; i++ )
			{
				const struct sockaddr_in *sin = (const struct sockaddr_in *)&reqs[i].ifr_addr;
				char ip[INET_ADDRSTRLEN];
				int score;

				if( sin->sin_family != AF_INET || ( ntohl( sin->sin_addr.s_addr ) >> 24 ) == 127 )
					continue;

				if( !inet_ntop( AF_INET, &sin->sin_addr, ip, sizeof( ip )))
					continue;

				// wifi / hotspot / ethernet first, mobile data last
				score = 1;
				if( !Q_strnicmp( reqs[i].ifr_name, "wlan", 4 ) || !Q_strnicmp( reqs[i].ifr_name, "swlan", 5 )
					|| !Q_strnicmp( reqs[i].ifr_name, "ap", 2 ) || !Q_strnicmp( reqs[i].ifr_name, "softap", 6 )
					|| !Q_strnicmp( reqs[i].ifr_name, "eth", 3 ))
					score = 2;

				Con_Printf( "  %-10s %s   ->   connect %s:%s\n", reqs[i].ifr_name, ip, ip, port );
				found++;

				if( score > bestscore )
				{
					bestscore = score;
					Q_snprintf( best, sizeof( best ), "connect %s:%s", ip, port );
				}
			}
		}

		close( sock );
	}

	// no interface answered: ask which address would be used for the default route (nothing is sent)
	if( !found )
	{
		struct sockaddr_in dst, me;
		socklen_t len = sizeof( me );
		int fd = socket( AF_INET, SOCK_DGRAM, 0 );

		memset( &dst, 0, sizeof( dst ));
		dst.sin_family = AF_INET;
		dst.sin_port = htons( 53 );
		inet_pton( AF_INET, "8.8.8.8", &dst.sin_addr );

		if( fd >= 0 && connect( fd, (struct sockaddr *)&dst, sizeof( dst )) == 0
			&& getsockname( fd, (struct sockaddr *)&me, &len ) == 0 )
		{
			char ip[INET_ADDRSTRLEN];

			if( inet_ntop( AF_INET, &me.sin_addr, ip, sizeof( ip )))
			{
				Con_Printf( "  %s   ->   connect %s:%s\n", ip, ip, port );
				Q_snprintf( best, sizeof( best ), "connect %s:%s", ip, port );
				found++;
			}
		}

		if( fd >= 0 )
			close( fd );
	}

	if( !found )
	{
		Con_Printf( "No network address found. Turn on wifi (or your hotspot) and try again.\n" );
		return;
	}

	Con_Printf( "Friends type this in their console:\n  ^2%s^7\n", best );
	Platform_SetClipboardText( best );
	Con_Printf( "(copied to the clipboard)\n" );
#else
	Con_Printf( "myip is not supported on this platform\n" );
#endif
}

void NET_Init( void )
{
''')

    rep('\tCvar_FullSet( "hostport", cmd, FCVAR_READ_ONLY );\n',
        '\tCvar_FullSet( "hostport", cmd, FCVAR_READ_ONLY );\n\tCmd_AddCommand( "myip", NET_MyIP_f, "show this device\'s network addresses and the command friends use to join" );\n')
    open(p, "w").write(s)

# ---- Android multicast lock ----
A = E + "android/app/src/main/"
pj = A + "java/su/xash/engine/XashActivity.java"
j = open(pj).read()
if "csdMulticast" not in j:
    def jrep(a, b):
        global j
        assert j.count(a) == 1, (a[:60], j.count(a))
        j = j.replace(a, b, 1)

    jrep("public class XashActivity extends SDLActivity {\n",
         "public class XashActivity extends SDLActivity {\n\tprivate android.net.wifi.WifiManager.MulticastLock csdMulticast;\n")
    jrep("\t\tsuper.onCreate(savedInstanceState);\n", """\t\tsuper.onCreate(savedInstanceState);

\t\t// CS-Droid: let Android deliver LAN broadcast packets while the game runs (server list, being found)
\t\ttry {
\t\t\tandroid.net.wifi.WifiManager wm = (android.net.wifi.WifiManager)
\t\t\t\tgetApplicationContext().getSystemService(android.content.Context.WIFI_SERVICE);
\t\t\tif (wm != null) {
\t\t\t\tcsdMulticast = wm.createMulticastLock("csdroid-lan");
\t\t\t\tcsdMulticast.setReferenceCounted(false);
\t\t\t\tcsdMulticast.acquire();
\t\t\t}
\t\t} catch (Throwable t) {
\t\t\tLog.w("csdroid", "multicast lock: " + t);
\t\t}
""")
    jrep("\t\tsuper.onDestroy();\n", """\t\tsuper.onDestroy();
\t\ttry {
\t\t\tif (csdMulticast != null && csdMulticast.isHeld()) csdMulticast.release();
\t\t} catch (Throwable t) {
\t\t\tLog.w("csdroid", "multicast release: " + t);
\t\t}
""")
    open(pj, "w").write(j)

pm = A + "AndroidManifest.xml"
m = open(pm).read()
if "CHANGE_WIFI_MULTICAST_STATE" not in m:
    assert m.count("<application") == 1, m.count("<application")
    m = m.replace("<application", '<uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE" />\n\t<application', 1)
    open(pm, "w").write(m)

print("myip command + multicast lock added")
