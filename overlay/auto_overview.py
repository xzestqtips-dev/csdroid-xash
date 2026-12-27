# Like GoldClient's hud_radar_takeshot: a map with no overview gets one made
# automatically the first time you host it. csd_auto_overview 0 turns it off.
E = "xash3d-fwgs/engine/client/"

def edit(path, old, new):
    s = open(E + path, errors="surrogateescape").read()
    if new in s:
        return
    if s.count(old) != 1:
        raise SystemExit("auto-overview: anchor not found in %s: %r" % (path, old))
    open(E + path, "w", errors="surrogateescape").write(s.replace(old, new, 1))

edit("client.h", "int CL_IsDevOverviewMode( void );",
     "int CL_IsDevOverviewMode( void );\nvoid CSD_OverviewTick( void );\nextern int csd_ov_frames;")

M = "cl_main.c"
edit(M, "int CL_IsDevOverviewMode( void )\n{\n", r'''int csd_ov_frames; // above zero while the automatic overview is being drawn
static CVAR_DEFINE_AUTO( csd_auto_overview, "1", FCVAR_ARCHIVE, "make missing radar overviews" );

void CSD_OverviewTick( void )
{
	static string done; // last map looked at
	static int wait;
	char path[MAX_QPATH];

	if( cls.state != ca_active || cls.signon != SIGNONS || cls.demoplayback || !SV_Active() || cls.key_dest != key_game )
	{
		csd_ov_frames = 0;
		return;
	}

	if( csd_ov_frames > 0 )
	{
		// the last overview frame is the one saved
		if( --csd_ov_frames == 1 && cls.scrshot_action == scrshot_inactive )
		{
			Q_snprintf( cls.shotname, sizeof( cls.shotname ), "overviews/%s.bmp", clgame.mapname );
			cls.scrshot_action = scrshot_mapshot;
		}
		else if( csd_ov_frames == 0 )
			CL_SetupOverviewParams(); // back to the normal numbers
		return;
	}

	if( !csd_auto_overview.value || !Q_strcmp( done, clgame.mapname ))
		return;

	Q_snprintf( path, sizeof( path ), "overviews/%s.txt", clgame.mapname );
	if( FS_FileExists( path, false ))
	{
		Q_strncpy( done, clgame.mapname, sizeof( done ));
		wait = 0;
		return;
	}

	if( ++wait < 120 ) // let the map settle first
		return;

	wait = 0;
	Q_strncpy( done, clgame.mapname, sizeof( done ));
	csd_ov_frames = 5;
	CL_SetupOverviewParams();
}

int CL_IsDevOverviewMode( void )
{
	if( csd_ov_frames > 0 )
		return 2;

''')
edit(M, "\tCvar_RegisterVariable( &dev_overview );\n",
     "\tCvar_RegisterVariable( &dev_overview );\n\tCvar_RegisterVariable( &csd_auto_overview );\n")
# overview images are 4:3 whatever the phone's shape
edit(M, "screenAspect = (float)refState.width / (float)refState.height;",
     "screenAspect = csd_ov_frames ? 4.0f / 3.0f : (float)refState.width / (float)refState.height;")
# don't let held buttons move the overview camera
edit(M, "if( !CL_IsDevOverviewMode() || r_showtextures.value )",
     "if( csd_ov_frames || !CL_IsDevOverviewMode() || r_showtextures.value )")

V = "cl_view.c"
edit(V, "float aspect = (float)refState.width / (float)refState.height;\n\n\tfloat size_x",
     "float aspect = csd_ov_frames ? 4.0f / 3.0f : (float)refState.width / (float)refState.height;\n\n\tfloat size_x")
import re
s = open(E + V, errors="surrogateescape").read()
if "CSD_OverviewTick" not in s:
    s, n = re.subn(r"\n(qboolean|void) V_PreRender\( void \)\n\{\n", lambda m: m.group(0) + "\tCSD_OverviewTick();\n\n", s)
    if n != 1:
        raise SystemExit("auto-overview: V_PreRender not found")
    open(E + V, "w", errors="surrogateescape").write(s)
print("ok auto overview")
