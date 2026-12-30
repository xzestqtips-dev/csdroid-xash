# More client cvars (weapon bob / shift) and engine download + missing-file handling.
# Runs after goldclient-features.sh. A step whose anchor is missing is skipped with a WARN
# line instead of failing the build.
import os

def edit(path, pairs, tag):
    try:
        s = open(path, errors="surrogateescape").read()
    except OSError:
        print("WARN cs16-features: skipped %s (no %s)" % (tag, path))
        return
    if tag in s:
        return
    for a, b in pairs:
        if s.count(a) != 1:
            print("WARN cs16-features: skipped %s (anchor not found in %s)" % (tag, path))
            return
    for a, b in pairs:
        s = s.replace(a, b, 1)
    open(path, "w", errors="surrogateescape").write(s)
    print("ok", tag)

C = "cs16-client/cl_dll/"
E = "xash3d-fwgs/engine/"
BS = chr(92)
NL = BS + "n"

# ------------------------------------------------------------------ client cvars
edit(C + "hud.cpp", [(
 '\tCVAR_CREATE( "hud_saytext_gap", "0", FCVAR_ARCHIVE );',
 '\tCVAR_CREATE( "hud_saytext_gap", "0", FCVAR_ARCHIVE );\n'
 '\t/* CS-Droid: weapon bob / shift cvars */\n'
 '\tCVAR_CREATE( "cl_bob_lower_amt", "0", FCVAR_ARCHIVE );\n'
 '\tCVAR_CREATE( "cl_bobstyle", "0", FCVAR_ARCHIVE );\n'
 '\tCVAR_CREATE( "viewmodel_shift", "0", FCVAR_ARCHIVE );\n'
 '\tCVAR_CREATE( "viewmodel_shift_left_amt", "1.5", FCVAR_ARCHIVE );\n'
 '\tCVAR_CREATE( "viewmodel_shift_right_amt", "1.5", FCVAR_ARCHIVE );\n'
 '\tCVAR_CREATE( "cl_minviewmodel", "0", FCVAR_ARCHIVE );')],
 "CS-Droid: weapon bob / shift cvars")

# helper
edit(C + "view.cpp", [(
 'void V_CalcNormalRefdef ( struct ref_params_s *pparams )\n{',
 '/* CS-Droid: cl_minviewmodel - plain, unmodified weapon presentation */\n'
 'static bool CSD_PlainViewmodel( void )\n{\n'
 '\tstatic cvar_t *c = gEngfuncs.pfnGetCvarPointer( "cl_minviewmodel" );\n'
 '\treturn c && c->value > 0.0f;\n}\n\n'
 'void V_CalcNormalRefdef ( struct ref_params_s *pparams )\n{')],
 "CSD_PlainViewmodel")

# cl_bobstyle + cl_bob_lower_amt (after the cl_bobamt block)
edit(C + "view.cpp", [(
 '\t\tview->angles[PITCH] -= bob * 0.3 * lat;\n\t}\n',
 '\t\tview->angles[PITCH] -= bob * 0.3 * lat;\n\t}\n'
 '\t{ /* CS-Droid: cl_bobstyle / cl_bob_lower_amt */\n'
 '\t\tstatic cvar_t *bs = gEngfuncs.pfnGetCvarPointer( "cl_bobstyle" );\n'
 '\t\tstatic cvar_t *bw = gEngfuncs.pfnGetCvarPointer( "cl_bob_lower_amt" );\n'
 '\t\tstatic cvar_t *bv2 = gEngfuncs.pfnGetCvarPointer( "cl_bobamt_vert" );\n'
 '\t\tstatic cvar_t *bl2 = gEngfuncs.pfnGetCvarPointer( "cl_bobamt_lat" );\n'
 '\t\tfloat vert = bv2 ? bv2->value : 1.0f, lat = bl2 ? bl2->value : 1.0f;\n'
 '\t\tfloat speed = sqrt( pparams->simvel[0] * pparams->simvel[0] + pparams->simvel[1] * pparams->simvel[1] );\n'
 '\t\tfloat frac = min( speed / 250.0f, 1.0f );\n'
 '\t\tint style = ( bs && !CSD_PlainViewmodel( )) ? (int)bs->value : 0;\n\t\tint k;\n\n'
 '\t\t/* 0 = classic, 1 = up/down only, 2 = figure eight, 3 = no bob */\n'
 '\t\tif( style == 1 || style == 3 )\n\t\t{\n'
 '\t\t\tview->angles[YAW]   += bob * 0.5 * lat;\n'
 '\t\t\tview->angles[ROLL]  += bob * 1 * lat;\n'
 '\t\t\tview->angles[PITCH] += bob * 0.3 * lat;\n\t\t}\n'
 '\t\tif( style == 3 )\n\t\t\tview->origin[2] -= bob * vert;\n'
 '\t\tif( style == 2 )\n\t\t{\n'
 '\t\t\tfloat sway = sin( pparams->time * 8.8f ) * frac * 0.6f;\n'
 '\t\t\tfor( k = 0; k < 3; k++ )\n\t\t\t\tview->origin[k] += pparams->right[k] * sway;\n\t\t}\n\n'
 '\t\t/* the weapon sinks a little while you move on the ground */\n'
 '\t\tif( bw && bw->value != 0.0f && pparams->onground && !CSD_PlainViewmodel( ))\n'
 '\t\t\tview->origin[2] -= bw->value * frac;\n'
 '\t}\n')],
 "CS-Droid: cl_bobstyle / cl_bob_lower_amt")

# viewmodel_shift (before the retract block)
edit(C + "view.cpp", [(
 '\t// CS-Droid: viewmodel_retract - pull the weapon back',
 '\t{ /* CS-Droid: viewmodel_shift - the weapon slides sideways while you strafe */\n'
 '\t\tstatic cvar_t *sh = gEngfuncs.pfnGetCvarPointer( "viewmodel_shift" );\n'
 '\t\tstatic cvar_t *sl = gEngfuncs.pfnGetCvarPointer( "viewmodel_shift_left_amt" );\n'
 '\t\tstatic cvar_t *sr = gEngfuncs.pfnGetCvarPointer( "viewmodel_shift_right_amt" );\n'
 '\t\tstatic float cur = 0.0f;\n'
 '\t\tfloat target = 0.0f;\n\t\tint k;\n\n'
 '\t\tif( sh && sh->value > 0.0f && pparams->health > 0 && !CSD_PlainViewmodel( ))\n\t\t{\n'
 '\t\t\tfloat f = DotProduct( pparams->simvel, pparams->right ) / 250.0f;\n\n'
 '\t\t\tf = max( -1.0f, min( f, 1.0f ));\n'
 '\t\t\t/* strafing right moves the weapon left, strafing left moves it right */\n'
 '\t\t\ttarget = f > 0.0f ? -f * ( sr ? sr->value : 1.5f ) : -f * ( sl ? sl->value : 1.5f );\n\t\t}\n\n'
 '\t\tcur += ( target - cur ) * min( pparams->frametime * 12.0f, 1.0f );\n\n'
 '\t\tif( cur > 0.001f || cur < -0.001f )\n'
 '\t\t{\n\t\t\tfor( k = 0; k < 3; k++ )\n\t\t\t\tview->origin[k] += pparams->right[k] * cur;\n\t\t}\n\t}\n\n'
 '\t// CS-Droid: viewmodel_retract - pull the weapon back')],
 "CS-Droid: viewmodel_shift")

# cl_minviewmodel turns the other custom weapon tweaks off
edit(C + "view.cpp", [
 ('\t\tfloat vert = bv ? bv->value : 1.0f, lat = bl ? bl->value : 1.0f;\n',
  '\t\tfloat vert = bv ? bv->value : 1.0f, lat = bl ? bl->value : 1.0f;\n\t\tif( CSD_PlainViewmodel( )) vert = lat = 1.0f;\n'),
 ('\t\tfloat oz = cz ? cz->value : 0.0f;\n',
  '\t\tfloat oz = cz ? cz->value : 0.0f;\n\t\tif( CSD_PlainViewmodel( )) ox = oy = oz = 0.0f;\n'),
 ('\t\tif( cr && cr->value > 0.0f && pparams->health > 0 )\n',
  '\t\tif( cr && cr->value > 0.0f && pparams->health > 0 && !CSD_PlainViewmodel( ))\n'),
 ], "if( CSD_PlainViewmodel( )) ox = oy = oz")

# ------------------------------------------------------------------ FastDL: retries + gzip switch
H = E + "common/http/net_http_xash.c"
edit(H, [
 ('\tqboolean url_in_server;\n\ttlsctx_t *tls;\n',
  '\tqboolean url_in_server;\n\ttlsctx_t *tls;\n\tint retries;\t/* CS-Droid: tries so far on the current server */\n\tqboolean no_retry;\t/* CS-Droid: the server said the file does not exist */\n'),
 ('static CVAR_DEFINE_AUTO( http_max_redirects,',
  'static CVAR_DEFINE_AUTO( cl_download_retries, "3", FCVAR_ARCHIVE | FCVAR_PRIVILEGED, "times to retry a failed download on the same server before trying the next one" );\n'
  'static CVAR_DEFINE_AUTO( cl_download_enable_gzip, "1", FCVAR_ARCHIVE | FCVAR_PRIVILEGED, "ask download servers for gzip compressed files" );\n'
  'static CVAR_DEFINE_AUTO( http_max_redirects,'),
 ('\tCvar_RegisterVariable( &http_max_redirects );\n',
  '\tCvar_RegisterVariable( &http_max_redirects );\n\tCvar_RegisterVariable( &cl_download_retries );\n\tCvar_RegisterVariable( &cl_download_enable_gzip );\n'),
 ('\t\t\t"User-Agent: %s' + BS + 'r' + NL + '"\n\t\t\t"Accept-Encoding: gzip, deflate' + BS + 'r' + NL + '"\n\t\t\t"Accept: */*' + BS + 'r' + NL + BS + 'r' + NL + '",\n\t\t\tfile->server->path, path_suffix,\n\t\t\tfile->server->host, file->server->port,\n\t\t\tuseragent );',
  '\t\t\t"User-Agent: %s' + BS + 'r' + NL + '"\n\t\t\t"%s"\n\t\t\t"Accept: */*' + BS + 'r' + NL + BS + 'r' + NL + '",\n\t\t\tfile->server->path, path_suffix,\n\t\t\tfile->server->host, file->server->port,\n\t\t\tuseragent,\n\t\t\tcl_download_enable_gzip.value ? "Accept-Encoding: gzip, deflate' + BS + 'r' + NL + '" : "" );'),
 ('\t\t// switch to next fastdl server if present\n\t\tif( file->server )\n\t\t{\n',
  '\t\t/* CS-Droid: cl_download_retries - try the same server again first */\n'
  '\t\tif( file->server && !file->no_retry && file->retries < (int)cl_download_retries.value )\n\t\t{\n'
  '\t\t\tfile->retries++;\n'
  '\t\t\tCon_Printf( S_WARN "retrying %s (%d/%d)' + NL + '", file->path, file->retries, (int)cl_download_retries.value );\n'
  '\t\t\tfile->pfn_process = HTTP_FileQueue;\n\t\t\treturn;\n\t\t}\n\n'
  '\t\tfile->retries = 0;\n\t\tfile->no_retry = false;\n\n'
  '\t\t// switch to next fastdl server if present\n\t\tif( file->server )\n\t\t{\n'),
 ('\t\t\t\t\tcase 404:\n\t\t\t\t\t\tCon_Printf( S_ERROR "%s: file not found' + NL + '", curfile->path );\n',
  '\t\t\t\t\tcase 404:\n\t\t\t\t\t\tcurfile->no_retry = true;\n\t\t\t\t\t\tCon_Printf( S_ERROR "%s: file not found' + NL + '", curfile->path );\n'),
 ], "cl_download_retries")

# ------------------------------------------------------------------ missing files: placeholders instead of a disconnect
M = E + "client/cl_main.c"
# newer engines wrap the fatal-resource test in CL_IsFatalIfMissing()
FATAL = "FBitSet( pRes->ucFlags, RES_FATALIFMISSING )"
try:
    if "CL_IsFatalIfMissing" in open(M, errors="surrogateescape").read():
        FATAL = "CL_IsFatalIfMissing( pRes )"
except OSError:
    pass  # edit() reports the missing file
edit(M, [
 ('CVAR_DEFINE_AUTO( cl_download_ingame,',
  'static CVAR_DEFINE_AUTO( cl_missing_fallback, "1", FCVAR_ARCHIVE, "use placeholder models and sprites instead of disconnecting when a server file is missing" );\n'
  'CVAR_DEFINE_AUTO( cl_download_ingame,'),
 ('\tCvar_RegisterVariable( &cl_download_ingame );\n',
  '\tCvar_RegisterVariable( &cl_download_ingame );\n\tCvar_RegisterVariable( &cl_missing_fallback );\n'),
 ('qboolean CL_PrecacheResources( void )\n{',
  '/* CS-Droid: stand-in for a model or sprite that is missing */\n'
  'static const char *CL_PlaceholderModel( const char *name )\n{\n'
  '\tconst char *ext = COM_FileExtension( name );\n\n'
  '\tif( !Q_stricmp( ext, "spr" ))\n\t\treturn "sprites/white.spr";\n'
  '\tif( !Q_stricmp( ext, "mdl" ))\n\t\treturn "models/w_weaponbox.mdl";\n'
  '\treturn NULL;\n}\n\n'
  'qboolean CL_PrecacheResources( void )\n{'),
 ('\t\t\t\t\t\tcl.models[pRes->nIndex] = Mod_ForName( pRes->szFileName, false, true );\n\n\t\t\t\t\t\tif( cl.models[pRes->nIndex] == NULL )\n\t\t\t\t\t\t{\n\t\t\t\t\t\t\tif( ' + FATAL + ')',
  '\t\t\t\t\t\tcl.models[pRes->nIndex] = Mod_ForName( pRes->szFileName, false, true );\n\n'
  '\t\t\t\t\t\tif( cl.models[pRes->nIndex] == NULL && cl_missing_fallback.value )\n\t\t\t\t\t\t{\n'
  '\t\t\t\t\t\t\tconst char *stand_in = CL_PlaceholderModel( pRes->szFileName );\n\n'
  '\t\t\t\t\t\t\tCon_Printf( S_WARN "%s is missing, using a placeholder' + NL + '", pRes->szFileName );\n'
  '\t\t\t\t\t\t\tif( stand_in )\n\t\t\t\t\t\t\t\tcl.models[pRes->nIndex] = Mod_ForName( stand_in, false, false );\n\t\t\t\t\t\t}\n\n'
  '\t\t\t\t\t\tif( cl.models[pRes->nIndex] == NULL )\n\t\t\t\t\t\t{\n\t\t\t\t\t\t\tif( ' + FATAL + ' && !cl_missing_fallback.value )'),
 ('\t\t\t\t\tif( !cl.sound_index[pRes->nIndex] )\n\t\t\t\t\t{\n\t\t\t\t\t\tif( ' + FATAL + ')',
  '\t\t\t\t\tif( !cl.sound_index[pRes->nIndex] )\n\t\t\t\t\t{\n\t\t\t\t\t\tif( ' + FATAL + ' && !cl_missing_fallback.value )'),
 ], "cl_missing_fallback")
