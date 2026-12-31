#!/bin/bash
# Weapon skin picker, pass 1: drop files in cstrike/skins/<weapon>/<skin>.mdl, then
# "csd_skin <weapon> <skin>". Client side only. Run from the directory holding cs16-client/ and xash3d-fwgs/.
set -euo pipefail
python3 - <<'PY'
def edit(path, old, new):
    s = open(path, "rb").read()
    nl = "\r\n" if b"\r\n" in s else "\n"
    old, new = [x.replace("\n", nl).encode() for x in (old, new)]
    if new in s:
        return
    if s.count(old) != 1:
        raise SystemExit("skins: anchor not found in %s: %r" % (path, old[:60]))
    open(path, "wb").write(s.replace(old, new))

WEAPONS = ("ak47 aug awp c4 deagle elite famas fiveseven flashbang g3sg1 galil glock18 hegrenade knife "
           "m249 m3 m4a1 mac10 mp5 p228 p90 scout sg550 sg552 smokegrenade tmp ump45 usp xm1014").split()

# create the folders where any file manager can reach them
j = "xash3d-fwgs/android/app/src/main/java/su/xash/engine/AssetLoaderActivity.java"
a = '\t\tnew File(media, "valve").mkdirs();\n'
edit(j, a, a + '\t\tfor (String w : "%s".split(" "))\n\t\t\tnew File(media, "cstrike/skins/" + w).mkdirs();\n' % " ".join(WEAPONS))

CODE = r'''
// CS-Droid: weapon skins
#include "r_studioint.h"
extern engine_studio_api_t IEngineStudio;

#define CSD_SKINS %d
static const char *g_csdWeapons[CSD_SKINS] = { %s };
static cvar_t *g_csdSkin[CSD_SKINS];

static int CsdWeaponIndex( const char *name, size_t len )
{
	for( int i = 0; i < CSD_SKINS; i++ )
		if( strlen( g_csdWeapons[i] ) == len && !strncmp( g_csdWeapons[i], name, len ) )
			return i;
	return -1;
}

static model_t *CsdLoadSkin( int weapon, const char *skin )
{
	char path[256];
	if( strchr( skin, '/' ) || strchr( skin, '\\' ) || strstr( skin, ".." ) )
		return NULL;
	snprintf( path, sizeof( path ), "skins/%%s/%%s.mdl", g_csdWeapons[weapon], skin );

	// don't hit the disk every frame for a file that isn't there
	static char missing[256];
	if( !strcmp( path, missing ) )
		return NULL;

	model_t *mod = IEngineStudio.Mod_ForName( path, 0 );
	if( !mod )
		snprintf( missing, sizeof( missing ), "%%s", path );
	return mod;
}

static void CsdSkinCommand( void )
{
	if( gEngfuncs.Cmd_Argc() != 3 )
	{
		gEngfuncs.Con_Printf( "csd_skin <weapon> <name|default>\n" );
		for( int i = 0; i < CSD_SKINS; i++ )
			if( g_csdSkin[i]->string[0] )
				gEngfuncs.Con_Printf( "  %%s: %%s\n", g_csdWeapons[i], g_csdSkin[i]->string );
		return;
	}

	const char *name = gEngfuncs.Cmd_Argv( 1 );
	const int i = CsdWeaponIndex( name, strlen( name ) );
	if( i < 0 )
	{
		gEngfuncs.Con_Printf( "Unknown weapon: %%s\n", name );
		return;
	}

	const char *skin = gEngfuncs.Cmd_Argv( 2 );
	if( !strcmp( skin, "default" ) )
		skin = "";
	else if( !CsdLoadSkin( i, skin ) )
	{
		gEngfuncs.Con_Printf( "Not found: skins/%%s/%%s.mdl\n", g_csdWeapons[i], skin );
		return;
	}
	gEngfuncs.Cvar_Set( g_csdSkin[i]->name, (char *)skin );
}

static void CsdSkinInit( void )
{
	static char names[CSD_SKINS][32];
	for( int i = 0; i < CSD_SKINS; i++ )
	{
		snprintf( names[i], sizeof( names[i] ), "csd_skin_%%s", g_csdWeapons[i] );
		g_csdSkin[i] = gEngfuncs.pfnRegisterVariable( names[i], "", FCVAR_ARCHIVE );
	}
	gEngfuncs.pfnAddCommand( "csd_skin", CsdSkinCommand );
}

// swaps only the model that gets drawn; the engine sets the stock one again next frame
static void CsdApplySkin( void )
{
	cl_entity_t *view = gEngfuncs.GetViewModel();
	if( !view || !view->model || strstr( view->model->name, "shield" ) )
		return;

	const char *v = strstr( view->model->name, "v_" );
	const char *dot = v ? strrchr( v, '.' ) : NULL;
	if( !dot )
		return;
	v += 2;
	size_t len = dot - v;
	if( len > 2 && !strncmp( v + len - 2, "_r", 2 ) )
		len -= 2;

	const int i = CsdWeaponIndex( v, len );
	if( i < 0 || !g_csdSkin[i] || !g_csdSkin[i]->string[0] )
		return;

	model_t *mod = CsdLoadSkin( i, g_csdSkin[i]->string );
	if( mod )
		view->model = mod;
}

''' % (len(WEAPONS), ", ".join('"%s"' % w for w in WEAPONS))

v = "cs16-client/cl_dll/view.cpp"
a = "void DLLEXPORT V_CalcRefdef( struct ref_params_s *pparams )\n"
if b"// CS-Droid: weapon skins" not in open(v, "rb").read():
    edit(v, a, CODE.lstrip("\n") + a)
a = "\t\tV_CalcNormalRefdef ( pparams );\n\t}\n"
edit(v, a, a + "\tCsdApplySkin();\n")
a = "void V_Init (void)\n{\n"
edit(v, a, a + "\tCsdSkinInit();\n")
print("ok skins")
PY
