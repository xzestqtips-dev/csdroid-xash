#!/bin/bash
# The rest of the GoldClient-style features. Code is written for this repo; cvar names and defaults
# follow GoldClient 2.5.7. No GoldClient art is included.
# Runs after goldclient-defaults.sh, from the directory holding cs16-client/ and xash3d-fwgs/.
# A missing anchor stops the build, so a feature cannot go missing without notice.
python3 - <<'PY'
import re
C = "cs16-client/cl_dll/"

def rd(p):
    return open(p, errors="surrogateescape", newline="").read().replace("\r\n", "\n")
def wr(p, s):
    open(p, "w", errors="surrogateescape", newline="").write(s)
def sub(p, old, new):
    s = rd(p)
    if s.count(old) != 1:
        raise SystemExit("gc-extras: %s: anchor %r found %d times" % (p, old[:60], s.count(old)))
    wr(p, s.replace(old, new))

if "CSD_GcRegister" in rd(C + "hud.cpp"):
    raise SystemExit(0)

# ------------------------------------------------------------------ shared code
GC = r'''// CS-Droid: tracers, smooth zoom, sniper scope lines, kill feed icons
#include "hud.h"
#include "cl_util.h"
#include "draw_util.h"
#include "triangleapi.h"
#include "weapontype.h"
#include "csd_gc.h"
#include <math.h>
#include <stdio.h>
#include <string.h>

extern float g_flPlayerSpeed;
extern int g_iPlayerFlags;

static const char *const csd_gc_cvars[][2] = {
	{ "cl_guntracer", "0" }, { "cl_guntracer_color", "255 255 255" }, { "cl_guntracer_offset", "48" },
	{ "cl_guntracer_speed", "3650" }, { "cl_guntracer_speed_maxmul", "1.25" },
	{ "fov_lerp_in", "0" }, { "fov_lerp_out", "0" }, { "fov_lerp_sniper_instant", "1" },
	{ "cl_crosshair_sniper_style", "0" }, { "cl_crosshair_sniper_width", "1" },
	{ "cl_crosshair_sniper_show_normal_inaccuracy", "0" },
	{ "cl_crosshairstyle", "0" }, { "cl_crosshair_friendly_warning", "0" },
	{ "cl_crosshair_dynamic_splitdist", "7" }, { "cl_crosshair_dynamic_splitalpha_innermod", "1" },
	{ "cl_crosshair_dynamic_splitalpha_outermod", "0.5" }, { "cl_crosshair_dynamic_maxdist_splitratio", "0.35" },
	{ "violence_vfxblood", "0" }, { "violence_vfxblood_color", "145 15 15" },
	{ "violence_vfxblood_gibs", "7" }, { "violence_vfxblood_bigdrops", "3" },
	{ "violence_vfxblood_burst_ratio", "4" }, { "violence_vfxblood_mist", "0.75" },
	{ "violence_vfxblood_small", "3" }, { "violence_vfxblood_splat", "1.5" }, { "violence_vfxblood_drops", "1.5" },
	{ "violence_vfxblood_headshot", "1" }, { "violence_vfxblood_grenade", "1" },
	{ "cl_corpsefall", "1" },
	{ "hud_deathnotice_iconcolor", "" }, { "hud_deathnotice_iconscale", "0.85" },
	{ "hud_deathnotice_iconshd", "1" }, { "hud_deathnotice_killrarity", "1" },
	{ "hud_deathnotice_panel_pos", "1" },
	{ "hud_radar_scale", "1" }, { "hud_radar_scale_with_scoreboard", "0" },
	{ "hud_radar_square_with_scoreboard", "0" }, { "hud_radar_showtracks", "0" },
	{ "hud_radar_map_shadecolor", "0" }, { "hud_radar_map_solidcolor", "0" },
	{ "hud_radar_map_outlinethickness", "0" }, { "hud_radar_map_outlinecolor", "10 10 10 255" },
	{ "hud_saytext_max", "5" }, { "hud_saytext_fade", "1" },
};

void CSD_GcRegister( void )
{
	for( size_t i = 0; i < sizeof( csd_gc_cvars ) / sizeof( csd_gc_cvars[0] ); i++ )
		CVAR_CREATE( csd_gc_cvars[i][0], csd_gc_cvars[i][1], FCVAR_ARCHIVE );
}

static float Cv( const char *n ) { return gEngfuncs.pfnGetCvarFloat( n ); }

static void Quad( float x1, float y1, float x2, float y2, int r, int g, int b, int a )
{
	gEngfuncs.pTriAPI->Color4ub( r, g, b, a );
	DrawUtils::Draw2DQuad( x1, y1, x2, y2 );
}

// ---------------------------------------------------------------- tracers
struct csd_tracer_t { float start[3], dir[3], len, born, speed; };
static csd_tracer_t tracers[64];
static unsigned int nextTracer;
static float lastOwnShot = -10.0f;

void CSD_NoteOwnShot( void ) { lastOwnShot = gEngfuncs.GetClientTime(); }

void CSD_TracerAdd( const float *src, const float *end, const float *forward, const float *right, const float *up, bool local )
{
	if( !Cv( "cl_guntracer" ))
		return;

	const float offset = Cv( "cl_guntracer_offset" );
	const float side = local ? ( Cv( "cl_righthand" ) ? 4.0f : -4.0f ) : 2.0f;
	csd_tracer_t &t = tracers[nextTracer++ % 64];
	float len = 0.0f, ahead = 0.0f;

	for( int i = 0; i < 3; i++ )
	{
		t.start[i] = src[i] + forward[i] * offset + right[i] * side - up[i] * 3.0f;
		t.dir[i] = end[i] - t.start[i];
		len += t.dir[i] * t.dir[i];
		ahead += t.dir[i] * forward[i];
	}
	t.len = sqrtf( len );

	// a wall closer than the barrel offset gets no tracer
	if( t.len < 32.0f || ahead <= 0.0f )
	{
		t.len = 0.0f;
		return;
	}

	for( int i = 0; i < 3; i++ )
		t.dir[i] /= t.len;
	t.born = gEngfuncs.GetClientTime();
	// longer shots fly faster, up to the multiplier
	t.speed = Cv( "cl_guntracer_speed" ) * bound( 1.0f, t.len / 2048.0f, max( 1.0f, Cv( "cl_guntracer_speed_maxmul" )));
}

void CSD_TracerDraw( void )
{
	const float now = gEngfuncs.GetClientTime();
	int r = 255, g = 255, b = 255;

	if( !Cv( "cl_guntracer" ))
		return;

	sscanf( gEngfuncs.pfnGetCvarString( "cl_guntracer_color" ), "%d %d %d", &r, &g, &b );

	gEngfuncs.pTriAPI->RenderMode( kRenderTransAdd );
	gEngfuncs.pTriAPI->CullFace( TRI_NONE );
	gEngfuncs.pTriAPI->Brightness( 1.0f );
	gRenderAPI.GL_Bind( 0, gHUD.m_WhiteTex );

	for( int n = 0; n < 64; n++ )
	{
		csd_tracer_t &t = tracers[n];
		if( t.len <= 0.0f )
			continue;

		float head = ( now - t.born ) * t.speed;
		float tail = head - 160.0f;
		if( head < 0.0f || tail >= t.len )
		{
			t.len = 0.0f;
			continue;
		}
		head = min( head, t.len );
		tail = max( tail, 0.0f );

		float a[3], c[3], v[3], s[3], sl = 0.0f;
		for( int i = 0; i < 3; i++ )
		{
			a[i] = t.start[i] + t.dir[i] * tail;
			c[i] = t.start[i] + t.dir[i] * head;
			v[i] = a[i] - gHUD.m_vecOrigin[i];
		}
		s[0] = t.dir[1] * v[2] - t.dir[2] * v[1];
		s[1] = t.dir[2] * v[0] - t.dir[0] * v[2];
		s[2] = t.dir[0] * v[1] - t.dir[1] * v[0];
		for( int i = 0; i < 3; i++ )
			sl += s[i] * s[i];
		if( sl < 0.0001f )
			continue;
		for( int i = 0; i < 3; i++ )
			s[i] *= 0.7f / sqrtf( sl );

		gEngfuncs.pTriAPI->Begin( TRI_QUADS );
		gEngfuncs.pTriAPI->Color4ub( r, g, b, 200 );
		gEngfuncs.pTriAPI->TexCoord2f( 0, 0 ); gEngfuncs.pTriAPI->Vertex3f( a[0] - s[0], a[1] - s[1], a[2] - s[2] );
		gEngfuncs.pTriAPI->TexCoord2f( 1, 0 ); gEngfuncs.pTriAPI->Vertex3f( a[0] + s[0], a[1] + s[1], a[2] + s[2] );
		gEngfuncs.pTriAPI->TexCoord2f( 1, 1 ); gEngfuncs.pTriAPI->Vertex3f( c[0] + s[0], c[1] + s[1], c[2] + s[2] );
		gEngfuncs.pTriAPI->TexCoord2f( 0, 1 ); gEngfuncs.pTriAPI->Vertex3f( c[0] - s[0], c[1] - s[1], c[2] - s[2] );
		gEngfuncs.pTriAPI->End();
	}
	gEngfuncs.pTriAPI->RenderMode( kRenderNormal );
}

// ---------------------------------------------------------------- smooth zoom
static bool SniperInHand( void )
{
	const int id = gHUD.m_Ammo.CSD_WeaponId();
	return id == WEAPON_AWP || id == WEAPON_SCOUT || id == WEAPON_SG550 || id == WEAPON_G3SG1;
}

float CSD_LerpFov( float target )
{
	static float cur, prevTarget, prevTime, zoomedFov, unzoomTime;
	const float now = gEngfuncs.GetClientTime();
	const float dt = bound( 0.0f, now - prevTime, 0.1f );
	bool snap = cur <= 0.0f || target <= 0.0f || now < prevTime || now - prevTime > 0.5f;

	prevTime = now;

	if( target != prevTarget )
	{
		if( prevTarget > 0.0f && prevTarget < 55.0f && target >= 55.0f )
		{
			zoomedFov = prevTarget;
			unzoomTime = now;
		}
		// the scope coming back by itself after a shot
		else if( Cv( "fov_lerp_sniper_instant" ) && SniperInHand() && target == zoomedFov
			&& now - unzoomTime < 2.5f && now - lastOwnShot < 2.5f )
			snap = true;
		prevTarget = target;
	}

	const float speed = Cv( target < cur ? "fov_lerp_in" : "fov_lerp_out" );
	if( snap || speed <= 0.0f || fabs( target - cur ) < 0.1f )
		cur = target;
	else
		cur += ( target - cur ) * ( 1.0f - exp( -speed * dt ));

	return cur;
}

// ---------------------------------------------------------------- sniper scope lines
void CSD_ScopeLines( float left, float right, float cx, float cy, float height )
{
	const int width = (int)bound( 1.0f, Cv( "cl_crosshair_sniper_width" ), 32.0f );
	float blur = 0.0f;

	if( Cv( "cl_crosshair_sniper_style" ) >= 1.0f )
	{
		blur = bound( 0.0f, g_flPlayerSpeed / 250.0f, 1.0f );
		if( !( g_iPlayerFlags & FL_ONGROUND ))
			blur += 1.0f;
		if( Cv( "cl_crosshair_sniper_show_normal_inaccuracy" ) && !( g_iPlayerFlags & FL_DUCKING ))
			blur += 0.12f;
		blur *= height / 60.0f;
	}

	const float half = width * 0.5f;
	if( blur < 1.0f )
	{
		Quad( left, cy - half, right, cy + half, 0, 0, 0, 255 );
		Quad( cx - half, 0, cx + half, height, 0, 0, 0, 255 );
		return;
	}

	// soft lines: a few faint copies spread over the blur width
	const float spread = half + blur;
	const int alpha = (int)bound( 24.0f, 400.0f * width / spread, 140.0f );
	for( int i = -3; i <= 3; i++ )
	{
		const float o = spread * i / 3.0f;
		Quad( left, cy + o - half - 1, right, cy + o + half + 1, 0, 0, 0, alpha );
		Quad( cx + o - half - 1, 0, cx + o + half + 1, height, 0, 0, 0, alpha );
	}
}

// ---------------------------------------------------------------- kill feed icons
// Optional high quality icons: gfx/hud/deathnotice/d_<name>.tga in the game folder.
static struct { char name[32]; int tex; } icons[64];
static int numIcons;

void CSD_IconReset( void ) { numIcons = 0; }

static int IconTex( const char *name )
{
	for( int i = 0; i < numIcons; i++ )
		if( !strcmp( icons[i].name, name ))
			return icons[i].tex;

	if( numIcons >= 64 || !g_iXash )
		return 0;

	char path[96];
	int len = 0, tex = 0;
	snprintf( path, sizeof( path ), "gfx/hud/deathnotice/%s.tga", name );
	byte *file = (byte *)gEngfuncs.COM_LoadFile( path, 5, &len );
	if( file )
	{
		gEngfuncs.COM_FreeFile( file );
		tex = gRenderAPI.GL_LoadTexture( path, NULL, 0, TF_NOMIPMAP | TF_CLAMP );
	}
	snprintf( icons[numIcons].name, sizeof( icons[0].name ), "%s", name );
	icons[numIcons++].tex = tex;
	return tex;
}

static float SpriteScale( void ) { return bound( 0.25f, Cv( "hud_deathnotice_iconscale" ) / 0.85f, 4.0f ); }
static float HdHeight( void ) { return ScreenHeight * 23.0f / 720.0f * bound( 0.1f, Cv( "hud_deathnotice_iconscale" ), 3.0f ); }
static int HdTex( const char *name ) { return Cv( "hud_deathnotice_iconshd" ) ? IconTex( name ) : 0; }

// width in HUD units; 0 when there is neither a picture nor a sprite
int CSD_IconWidth( const char *name )
{
	const int tex = HdTex( name );
	if( tex )
	{
		const int tw = (int)gRenderAPI.RenderGetParm( PARM_TEX_WIDTH, tex );
		const int th = (int)gRenderAPI.RenderGetParm( PARM_TEX_HEIGHT, tex );
		return th > 0 ? (int)( HdHeight() * tw / th ) : 0;
	}
	const int spr = gHUD.GetSpriteIndex( name );
	return spr >= 0 ? (int)( gHUD.GetSpriteRect( spr ).Width() * SpriteScale( )) : 0;
}

// y is the middle of the row
void CSD_IconDraw( const char *name, int x, int y, int r, int g, int b, float fade )
{
	const int tex = HdTex( name ), w = CSD_IconWidth( name );
	if( tex )
	{
		const float h = HdHeight(), s = gHUD.m_flScale;
		gEngfuncs.pTriAPI->RenderMode( kRenderTransTexture );
		gEngfuncs.pTriAPI->CullFace( TRI_NONE );
		gRenderAPI.GL_Bind( 0, tex );
		gEngfuncs.pTriAPI->Color4ub( r, g, b, (int)( 255 * fade ));
		DrawUtils::Draw2DQuad( x * s, ( y - h / 2 ) * s, ( x + w ) * s, ( y + h / 2 ) * s );
		gEngfuncs.pTriAPI->RenderMode( kRenderNormal );
		return;
	}

	const int spr = gHUD.GetSpriteIndex( name );
	if( spr < 0 )
		return;
	wrect_t rc = gHUD.GetSpriteRect( spr );
	const float k = SpriteScale();
	SPR_Set( gHUD.GetSprite( spr ), (int)( r * fade ), (int)( g * fade ), (int)( b * fade ));
	if( fabs( k - 1.0f ) < 0.01f )
		SPR_DrawAdditive( 0, x, y - rc.Height() / 2, &rc );
	else
		gEngfuncs.pfnSPR_DrawGeneric( 0, x, y - (int)( rc.Height() * k / 2 ), &rc, 0x0302 /* GL_SRC_ALPHA */, 1 /* GL_ONE */, w, (int)( rc.Height() * k ));
}
'''
wr(C + "csd_gc.cpp", GC)
wr(C + "include/csd_gc.h", '''#pragma once
void CSD_GcRegister( void );
void CSD_NoteOwnShot( void );
void CSD_TracerAdd( const float *src, const float *end, const float *forward, const float *right, const float *up, bool local );
void CSD_TracerDraw( void );
float CSD_LerpFov( float target );
void CSD_ScopeLines( float left, float right, float cx, float cy, float height );
void CSD_IconReset( void );
int CSD_IconWidth( const char *name );
void CSD_IconDraw( const char *name, int x, int y, int r, int g, int b, float fade );
''')

for f in ("hud.cpp", "hud_update.cpp", "tri.cpp", "events/ev_cs16.cpp", "hud/sniperscope.cpp", "death.cpp"):
    s = rd(C + f)
    if '#include "hud.h"' not in s:
        s = '#include "hud.h"\n' + s
    wr(C + f, s.replace('#include "hud.h"', '#include "hud.h"\n#include "csd_gc.h"', 1))

sub(C + "hud.cpp", '\tCVAR_CREATE( "hud_speedometer", "0", FCVAR_ARCHIVE );',
    '\tCSD_GcRegister();\n\tCVAR_CREATE( "hud_speedometer", "0", FCVAR_ARCHIVE );')
sub(C + "hud.h", "\tvoid DrawCrosshair( int weaponId );\n",
    "\tvoid DrawCrosshair( int weaponId );\n\tint CSD_WeaponId() const { return m_pWeapon ? m_pWeapon->iId : 0; }\n")

# ------------------------------------------------------------------ tracers, zoom, scope
# the live firing code is events/ev_cs16.cpp (ev_hldm.cpp is not built); one tracer per bullet
sub(C + "events/ev_cs16.cpp", "CSD_SmokeBullet( vecShotSrc, tr.endpos );\n",
    "CSD_SmokeBullet( vecShotSrc, tr.endpos );\n\n"
    "\t\t\tif( iShotPenetration == iPenetration )\n\t\t\t{\n"
    "\t\t\t\tif( EV_IsLocal( idx ))\n\t\t\t\t\tCSD_NoteOwnShot();\n"
    "\t\t\t\tCSD_TracerAdd( vecShotSrc, tr.endpos, forward, right, up, EV_IsLocal( idx ));\n\t\t\t}\n")
sub(C + "tri.cpp", "\tCSD_SmokeDraw();\n", "\tCSD_SmokeDraw();\n\tCSD_TracerDraw();\n")
sub(C + "hud_update.cpp", "cdata->fov = m_iFOV;", "cdata->fov = CSD_LerpFov( m_iFOV );")
sub(C + "hud/sniperscope.cpp",
    "\t\tDrawUtils::Draw2DQuad( left, centery + 1, right, centery + 2 );\n\t\tDrawUtils::Draw2DQuad( centerx - 1, 0, centerx, TrueHeight );\n",
    "\t\tgEngfuncs.pTriAPI->RenderMode( kRenderTransAlpha );\n\t\tCSD_ScopeLines( left, right, centerx, centery, TrueHeight );\n")

# ------------------------------------------------------------------ crosshair styles
A = C + "ammo.cpp"
sub(A, 'if( g_iXash && gEngfuncs.pfnGetCvarFloat( "cl_crosshair_gc" ))',
       'const int csdStyle = (int)gEngfuncs.pfnGetCvarFloat( "cl_crosshairstyle" ); /* 6 = legacy 1.6 lines below */\n\n'
       '\tif( g_iXash && csdStyle != 6 && gEngfuncs.pfnGetCvarFloat( "cl_crosshair_gc" ))')
sub(A, "\t\tcvar_t **slot[] = { &xhair_size,",
'''		// 0 default, 1 default static, 2 split, 3 accurate, 4 static, 5 old CS
		static cvar_t move, gapv;
		move = scale;
		gapv = *gEngfuncs.pfnGetCvarPointer( "cl_crosshairgap" );
		if( csdStyle == 1 ) { scale.value = 1.0f; move.value = 0.0f; }
		if( csdStyle == 2 || csdStyle == 3 ) scale.value = move.value = 1.0f;
		if( csdStyle == 4 ) scale.value = move.value = 0.0f;
		if( csdStyle == 5 ) { scale.value = 2.0f; move.value = 0.0f; }
		if( csdStyle == 3 )
			gapv.value += g_flPlayerSpeed / 40.0f + (( g_iPlayerFlags & FL_ONGROUND ) ? 0.0f : 6.0f );

		if( gEngfuncs.pfnGetCvarFloat( "cl_crosshair_friendly_warning" ) && gHUD.m_StatusBar.CSD_AimsAtFriend( ))
			snprintf( colorText, sizeof( colorText ), "255 60 60 %d", a );
		g_csd_split = ( csdStyle == 2 );

		cvar_t **slot[] = { &xhair_size,''')
sub(A, "gEngfuncs.pfnGetCvarPointer( \"cl_crosshairsize\" ), gEngfuncs.pfnGetCvarPointer( \"cl_crosshairgap\" ),",
       "gEngfuncs.pfnGetCvarPointer( \"cl_crosshairsize\" ), &gapv,")
sub(A, "&color, &pad, &scale, &scale };", "&color, &pad, &scale, &move };")
sub(A, "for( int i = 0; i < 10; i++ ) *slot[i] = keep[i];\n", "for( int i = 0; i < 10; i++ ) *slot[i] = keep[i];\n\t\tg_csd_split = false;\n")
sub(A, "// CS-Droid: gc crosshair\nstatic const char", "// CS-Droid: gc crosshair\nstatic bool g_csd_split;\nstatic const char")
# split style: once the gap has opened far enough, the inner part of each pip stays put
sub(A, "\tif ( xhair_dot->value )\n\t\tDrawCrosshairSection( x0, y0, x1, y1 );\n",
'''	const int csdRest = ScaleForRes( 4.0f + xhair_gap->value, ScreenHeight * gHUD.m_flScale );
	const float csdDist = ScaleForRes( gEngfuncs.pfnGetCvarFloat( "cl_crosshair_dynamic_splitdist" ), ScreenHeight * gHUD.m_flScale );
	if( g_csd_split && gap - csdRest > csdDist )
	{
		const float ratio = bound( 0.0f, gEngfuncs.pfnGetCvarFloat( "cl_crosshair_dynamic_maxdist_splitratio" ), 1.0f );
		const int outLen = max( 1, (int)( length * ratio )), inLen = max( 1, length - outLen );
		const float mod[2] = { gEngfuncs.pfnGetCvarFloat( "cl_crosshair_dynamic_splitalpha_innermod" ),
			gEngfuncs.pfnGetCvarFloat( "cl_crosshair_dynamic_splitalpha_outermod" ) };
		char *full = (char *)xhair_color->string;
		int c[4] = { 50, 250, 50, 255 };
		sscanf( full, "%d %d %d %d", &c[0], &c[1], &c[2], &c[3] );

		for( int k = 0; k < 2; k++ )
		{
			char part[32];
			snprintf( part, sizeof( part ), "%d %d %d %d", c[0], c[1], c[2], (int)( c[3] * bound( 0.0f, mod[k], 1.0f )));
			xhair_color->string = part;
			const int from = ( k == 0 ? csdRest : gap + inLen ) + thickness / 2;
			const int to = from + ( k == 0 ? inLen : outLen );
			if( !xhair_t->value )
				DrawCrosshairSection( x0, center_y - to, x1, center_y - from );
			DrawCrosshairSection( x0, center_y + from, x1, center_y + to );
			DrawCrosshairSection( center_x - to, y0, center_x - from, y1 );
			DrawCrosshairSection( center_x + from, y0, center_x + to, y1 );
			xhair_color->string = full;
		}
		if( xhair_dot->value )
			DrawCrosshairSection( x0, y0, x1, y1 );
		gEngfuncs.pTriAPI->RenderMode( kRenderNormal );
		return;
	}

	if ( xhair_dot->value )
		DrawCrosshairSection( x0, y0, x1, y1 );
''')
# status bar value 1 is 1 while the player under the crosshair is a teammate
sub(C + "hud.h", "\tint m_iStatusValues[MAX_STATUSBAR_VALUES];",
    "public:\n\tbool CSD_AimsAtFriend() const { return m_iStatusValues[1] == 1 && m_iStatusValues[2] > 0; }\nprivate:\n\tint m_iStatusValues[MAX_STATUSBAR_VALUES];")

# ------------------------------------------------------------------ kill feed
D = C + "death.cpp"
sub(D, "\tfloat flCsdSpawn; /* CS-Droid: gc fade */\n",
       "\tfloat flCsdSpawn; /* CS-Droid: gc fade */\n\tint iRarity;\n\tchar szWeapon[32];\n")
sub(D, "\tCSD_UT_Reset();\n}", "\tCSD_UT_Reset();\n\tCSD_IconReset();\n}")
sub(D, "int CHudDeathNotice :: VidInit( void )\n{\n", "int CHudDeathNotice :: VidInit( void )\n{\n\tCSD_IconReset();\n")

# message: flags 1 = victim position, 2 = assistant, 4 = rarity bits
s = rd(D)
a = s.index('\t// CS-Droid: show "Killer + Assistant"')
b = s.index("\t// Find the sprite in the list", a)
s = s[:a] + '''	// CS-Droid: position, "Killer + Assistant" and rarity
	rgDeathNoticeList[i].iRarity = headshot ? 1 : 0;
	int csdFlags = reader.ReadLong();
	if( csdFlags > 0 )
	{
		if( csdFlags & 0x001 )
			for( int c = 0; c < 3; c++ )
				reader.ReadCoord();

		if( csdFlags & 0x002 )
		{
			int csdAssist = reader.ReadByte();
			if( csdAssist >= 1 && csdAssist <= MAX_PLAYERS && g_PlayerInfoList[csdAssist].name
				&& !rgDeathNoticeList[i].bSuicide )
			{
				strlcat( rgDeathNoticeList[i].szKiller, " + ", sizeof( rgDeathNoticeList[i].szKiller ));
				strlcat( rgDeathNoticeList[i].szKiller, g_PlayerInfoList[csdAssist].name, sizeof( rgDeathNoticeList[i].szKiller ));
			}
		}

		if( csdFlags & 0x004 )
			rgDeathNoticeList[i].iRarity |= reader.ReadLong();
	}
	strlcpy( rgDeathNoticeList[i].szWeapon, killedwith, sizeof( rgDeathNoticeList[i].szWeapon ));

''' + s[b:]

# the drawing function is replaced as a whole
a = s.index("int CHudDeathNotice :: Draw( float flTime )")
b = s.index("// This message handler may be better off elsewhere", a)
DRAW = r'''// CS-Droid: kill rarity icons, with a short label when there is no picture
static const struct { int bit; const char *icon, *label; } csd_rarity[] = {
	{ 0x002, "d_blind_kill", "BLIND" }, { 0x020, "d_assist_flash", "FLASH" }, { 0x200, "d_inair_kill", "AIR" },
	{ 0x004, "d_noscope", "NOSCOPE" }, { 0x010, "d_smoke_kill", "SMOKE" }, { 0x008, "d_penetrate", "WALL" },
	{ 0x001, "d_headshot", "HS" }, { 0x0C0, "d_domination", "DOM" }, { 0x100, "d_revenge", "REVENGE" },
};

int CHudDeathNotice :: Draw( float flTime )
{
	CSD_UT_Draw( flTime );

	const int style = (int)gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_style" );
	const bool right = gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_panel_pos" ) != 0.0f;
	const bool rarity = gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_killrarity" ) != 0.0f;
	const float alphaBg = bound( 0.0f, gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_bg" ), 1.0f );
	const float thick = bound( -20.0f, gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_outlinethickness" ), 20.0f );
	const int tall = ScreenHeight * 23 / 720;
	const int gap = ScreenHeight * bound( 0, (int)gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_gap" ), 32 ) / 720;
	const bool draw = gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_draw" ) != 0.0f;
	int i;

	for( i = 0; i < MAX_DEATHNOTICES; i++ )
	{
		if( rgDeathNoticeList[i].iId == 0 )
			break;

		DeathNoticeItem &d = rgDeathNoticeList[i];
		if( d.flDisplayTime < flTime )
		{
			memmove( &rgDeathNoticeList[i], &rgDeathNoticeList[i+1], sizeof(DeathNoticeItem) * (MAX_DEATHNOTICES - i) );
			i--;
			continue;
		}
		d.flDisplayTime = min( d.flDisplayTime, flTime + DEATHNOTICE_DISPLAY_TIME );
		if( !draw )
			continue;

		float f = 1.0f;
		if( gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_fade" ))
		{
			const float in = ( flTime - d.flCsdSpawn ) / 0.2f;
			const float out = ( d.flDisplayTime - flTime ) / 0.5f;
			f = bound( 0.0f, in < out ? in : out, 1.0f );
		}

		// on the left it goes below the radar
		const int first = g_iUser1 ? ScreenHeight / 5 : !right ? ScreenHeight * 2 / 5 : style < 2 ? (int)YRES( 32 ) : ScreenHeight * 12 / 720;
		const int top = first + ( tall + gap ) * i;
		const int mid = top + tall / 2;
		const int texty = mid - 8;
		const char *weapon = ( d.iId == -1 || !CSD_IconWidth( d.szWeapon )) ? "d_skull" : d.szWeapon;
		const bool mine = d.bCsdKillerMe || d.bCsdVictimMe;

		// which rarity icons this row shows
		int bits = d.iHeadShotId ? 0x001 : 0;
		if( rarity )
			bits |= d.iRarity;

		int width = 12 + CSD_IconWidth( weapon );
		if( !d.bSuicide )
			width += 5 + DrawUtils::ConsoleStringLen( d.szKiller );
		for( const auto &k : csd_rarity )
			if( bits & k.bit )
				width += 3 + ( CSD_IconWidth( k.icon ) ? CSD_IconWidth( k.icon ) : DrawUtils::ConsoleStringLen( k.label ));
		if( !d.bNonPlayerKill )
			width += 5 + DrawUtils::ConsoleStringLen( d.szVictim );

		const int margin = ScreenWidth * 14 / 1280;
		const int left = right ? ScreenWidth - margin - width : margin;
		int edge = (int)( fabs( thick ) * ScreenHeight / 720 );
		if( thick != 0.0f && edge < 1 )
			edge = 1;

		int bx = left, by = top, bw = width, bh = tall;
		if( thick < 0.0f )
		{
			bx -= edge; by -= edge; bw += edge * 2; bh += edge * 2;
		}

		if( style == 1 )
		{
			// CSO style: a strip that fades out to the side, gold for your kills, red for your deaths
			const int cr = d.bCsdVictimMe ? 150 : d.bCsdKillerMe ? 190 : 0;
			const int cg = d.bCsdVictimMe ? 20 : d.bCsdKillerMe ? 130 : 0;
			const int steps = 16;
			for( int k = 0; k < steps; k++ )
			{
				const int x0 = left + width * k / steps, x1 = left + width * ( k + 1 ) / steps;
				const int step = right ? k : steps - 1 - k;
				gEngfuncs.pfnFillRGBABlend( x0, top, x1 - x0, tall, cr, cg, 0, (int)( f * ( 40 + 180 * step / steps )));
			}
			if( mine )
				gEngfuncs.pfnFillRGBABlend( left, top + tall - 2, width, 2, 255, d.bCsdVictimMe ? 60 : 200, 40, (int)( f * 255 ));
		}
		else if( style >= 2 )
		{
			const float base = alphaBg > 0.0f ? alphaBg : 0.35f;
			if( style >= 3 )
				gEngfuncs.pfnFillRGBABlend( left, top, width, tall, d.bCsdVictimMe ? 255 : 0, d.bCsdVictimMe ? 95 : 0, d.bCsdVictimMe ? 80 : 0,
					(int)( f * min( 255.0f, base * 255.0f * ( d.bCsdVictimMe ? 2.4f : 1.0f ))));
			if( mine && edge > 0 )
			{
				const int a = (int)( f * 240 );
				gEngfuncs.pfnFillRGBABlend( bx, by, bw, edge, 215, 45, 30, a );
				gEngfuncs.pfnFillRGBABlend( bx, by + bh - edge, bw, edge, 215, 45, 30, a );
				gEngfuncs.pfnFillRGBABlend( bx, by, edge, bh, 215, 45, 30, a );
				gEngfuncs.pfnFillRGBABlend( bx + bw - edge, by, edge, bh, 215, 45, 30, a );
			}
		}

		int r = 255, g = 80, b = 0;
		if( style >= 1 )
			r = g = b = 235;
		int cr, cg, cb;
		if( sscanf( gEngfuncs.pfnGetCvarString( "hud_deathnotice_iconcolor" ), "%d %d %d", &cr, &cg, &cb ) == 3 )
		{
			r = bound( 0, cr, 255 ); g = bound( 0, cg, 255 ); b = bound( 0, cb, 255 );
		}
		if( d.bTeamKill )
		{
			r = 10; g = 240; b = 10;
		}

		int x = left + 6;
		if( !d.bSuicide )
		{
			if( d.KillerColor )
				DrawUtils::SetConsoleTextColor( d.KillerColor[0] * f, d.KillerColor[1] * f, d.KillerColor[2] * f );
			DrawUtils::DrawConsoleString( x, texty, d.szKiller );
			x += DrawUtils::ConsoleStringLen( d.szKiller ) + 5;
		}

		CSD_IconDraw( weapon, x, mid, r, g, b, f );
		x += CSD_IconWidth( weapon );

		for( const auto &k : csd_rarity )
		{
			if( !( bits & k.bit ))
				continue;
			x += 3;
			const int w = CSD_IconWidth( k.icon );
			if( w )
			{
				CSD_IconDraw( k.icon, x, mid, r, g, b, f );
				x += w;
			}
			else
			{
				DrawUtils::SetConsoleTextColor( r / 255.0f * f, g / 255.0f * f, b / 255.0f * f );
				DrawUtils::DrawConsoleString( x, texty, k.label );
				x += DrawUtils::ConsoleStringLen( k.label );
			}
		}

		if( !d.bNonPlayerKill )
		{
			if( d.VictimColor )
				DrawUtils::SetConsoleTextColor( d.VictimColor[0] * f, d.VictimColor[1] * f, d.VictimColor[2] * f );
			DrawUtils::DrawConsoleString( x + 5, texty, d.szVictim );
		}
	}

	if( i == 0 && !CSD_UT_Showing( flTime ))
		m_iFlags &= ~HUD_DRAW;

	return 1;
}

'''
wr(D, s[:a] + DRAW + s[b:])

# blood burst and gibs on headshot / grenade deaths
sub(D, "\tCSD_UT_Death( killer, victim, headshot, killedwith + 2 );\n",
'''	CSD_UT_Death( killer, victim, headshot, killedwith + 2 );

	// CS-Droid: violence_vfxblood - body burst
	if( gEngfuncs.pfnGetCvarFloat( "violence_vfxblood" ) && victim >= 1 && victim <= MAX_PLAYERS
		&& (( headshot && gEngfuncs.pfnGetCvarFloat( "violence_vfxblood_headshot" ))
		|| ( !strcmp( killedwith, "d_grenade" ) && gEngfuncs.pfnGetCvarFloat( "violence_vfxblood_grenade" ))))
	{
		cl_entity_t *v = gEngfuncs.GetEntityByIndex( victim );
		const int gibs = gEngfuncs.pEventAPI->EV_FindModelIndex( "models/hgibs.mdl" );
		if( v && v->curstate.messagenum )
		{
			Vector at = v->origin, vel( 0, 0, 160 ), size( 16, 16, 24 );
			if( headshot )
				at.z += 24;
			if( gibs )
				gEngfuncs.pEfxAPI->R_BreakModel( at, size, vel, 20.0f, 4.0f,
					(int)bound( 0.0f, gEngfuncs.pfnGetCvarFloat( "violence_vfxblood_gibs" ), 32.0f ), gibs, BREAK_FLESH );
			gEngfuncs.pEfxAPI->R_BloodStream( at, vel, 70, 160 );
		}
	}
''')
for inc in ('"event_api.h"', '"r_efx.h"', '"const.h"'):
    if "#include " + inc not in rd(D):
        sub(D, '#include "csd_gc.h"\n', '#include "csd_gc.h"\n#include %s\n' % inc)

# ------------------------------------------------------------------ corpses
E = C + "events/ev_cs16.cpp"
s = rd(E)
a = s.index("void RemoveBody( TEMPENTITY *te, float frametime, float current_time )")
b = s.index("void HitBody(", a)
wr(E, s[:a] + '''void RemoveBody( TEMPENTITY *te, float frametime, float current_time )
{
	// CS-Droid: after cl_corpsestay, sink into the ground (cl_corpsefall 1) or fade out
	const float over = current_time - te->entity.curstate.fuser2;
	if( over < 0.0f )
		return;

	if( gEngfuncs.pfnGetCvarFloat( "cl_corpsefall" ))
	{
		te->flags &= ~( FTENT_COLLIDEWORLD | FTENT_BODYTRACE | FTENT_BODYGRAVITY | FTENT_FADEOUT );
		te->entity.origin.z -= 6.0f * frametime;
	}
	else
	{
		te->entity.curstate.rendermode = kRenderTransTexture;
		te->entity.curstate.renderamt = (int)bound( 0.0f, 255.0f * ( 1.0f - over / 8.0f ), 255.0f );
	}
}

''' + s[b:])

# ------------------------------------------------------------------ radar
R = C + "hud/radar.cpp"
sub(R, 'static bool CSD_RadarSquare( void ) { return gEngfuncs.pfnGetCvarFloat( "hud_radar_square" ) != 0.0f; }',
'''static bool CSD_Scores( void ) { return gHUD.m_Scoreboard.m_bShowscoresHeld || gHUD.m_Scoreboard.m_bForceDraw; }
static bool CSD_RadarSquare( void )
{
	return gEngfuncs.pfnGetCvarFloat( "hud_radar_square" ) != 0.0f
		|| ( CSD_Scores() && gEngfuncs.pfnGetCvarFloat( "hud_radar_square_with_scoreboard" ) != 0.0f );
}

// size of the round radar
static float CSD_RadarSize( void )
{
	const float big = gEngfuncs.pfnGetCvarFloat( "hud_radar_scale_with_scoreboard" );
	if( CSD_Scores() && big > 0.0f )
		return bound( 0.5f, big, 3.0f );
	return bound( 0.5f, gEngfuncs.pfnGetCvarFloat( "hud_radar_scale" ), 3.0f );
}

// hud_radar_showtracks: where each teammate was during the last few seconds
#define CSD_TRACK 24
static float csd_track[33][CSD_TRACK][2];
static int csd_track_n[33], csd_track_head[33];
static float csd_track_time;''')
sub(R, "const float R = ( cl_radarsize->value > 20.0f ? cl_radarsize->value : 70.0f ) * s;",
       "const float R = ( cl_radarsize->value > 20.0f ? cl_radarsize->value : 70.0f ) * s * CSD_RadarSize();")
s = rd(R)
a = s.index("void CHudRadar::DrawCircular( float flTime )")
head, tail = s[:a], s[a:]
mark = "\tfor( int i = 0; i < 33; i++ )\n\t{\n\t\tif( i == gHUD.m_Scoreboard.m_iPlayerNum || g_PlayerExtraInfo[i].dead )\n"
if tail.count(mark) != 1:
    raise SystemExit("gc-extras: radar player loop not found")
tail = tail.replace(mark, '''	if( gEngfuncs.pfnGetCvarFloat( "hud_radar_showtracks" ))
	{
		const bool sample = flTime - csd_track_time >= 0.2f || flTime < csd_track_time;
		if( sample )
			csd_track_time = flTime;

		for( int i = 0; i < 33; i++ )
		{
			if( i == gHUD.m_Scoreboard.m_iPlayerNum || g_PlayerExtraInfo[i].dead || g_PlayerExtraInfo[i].teamnumber != iTeamNumber )
			{
				csd_track_n[i] = 0;
				continue;
			}
			if( sample )
			{
				csd_track_head[i] = ( csd_track_head[i] + 1 ) % CSD_TRACK;
				csd_track[i][csd_track_head[i]][0] = g_PlayerExtraInfo[i].origin.x;
				csd_track[i][csd_track_head[i]][1] = g_PlayerExtraInfo[i].origin.y;
				if( csd_track_n[i] < CSD_TRACK )
					csd_track_n[i]++;
			}
			for( int k = 0; k < csd_track_n[i]; k++ )
			{
				const float *p = csd_track[i][( csd_track_head[i] - k + CSD_TRACK ) % CSD_TRACK];
				const float dx = p[0] - me.x, dy = p[1] - me.y;
				const float fwd = dx * fx + dy * fy, side = dx * rx + dy * ry;
				if(( CSD_RadarSquare() ? fmax( fabs( fwd ), fabs( side )) : sqrt( fwd * fwd + side * side )) > range * 0.92f )
					continue;
				const float px = cx + side * R / range, py = cy - fwd * R / range, h = 1.0f * s;
				const int a = 180 * ( CSD_TRACK - k ) / CSD_TRACK;
				Radar_Tri( px - h, py - h, px + h, py - h, px + h, py + h, tr, tg, tb, a );
				Radar_Tri( px - h, py - h, px + h, py + h, px - h, py + h, tr, tg, tb, a );
			}
		}
	}

''' + mark, 1)
wr(R, head + tail)

# map colors: applied to the overview picture as it is loaded
sub(R, "static void Radar_LoadMap( void )\n{\n",
r'''// shade tints the picture, solid paints it one color, outline draws its border. "0" = off
static bool Radar_Color( const char *cvar, int *c )
{
	c[3] = 255;
	return sscanf( gEngfuncs.pfnGetCvarString( cvar ), "%d %d %d %d", &c[0], &c[1], &c[2], &c[3] ) >= 3;
}

static void Radar_Recolor( byte *px, int w, int h )
{
	int shade[4], solid[4], line[4];
	const bool hasShade = Radar_Color( "hud_radar_map_shadecolor", shade );
	const bool hasSolid = Radar_Color( "hud_radar_map_solidcolor", solid );
	const int thick = (int)bound( 0.0f, gEngfuncs.pfnGetCvarFloat( "hud_radar_map_outlinethickness" ), 8.0f );
	const bool hasLine = thick > 0 && Radar_Color( "hud_radar_map_outlinecolor", line );
	byte *src = NULL;

	if( hasLine && ( src = (byte *)malloc( w * h * 4 )))
		memcpy( src, px, w * h * 4 );

	for( int y = 0; y < h; y++ )
	{
		for( int x = 0; x < w; x++ )
		{
			byte *p = px + ( y * w + x ) * 4;
			const byte *o = src ? src + ( y * w + x ) * 4 : p;
			if( !o[0] && !o[1] && !o[2] ) // outside the map
				continue;

			bool border = false;
			for( int k = 1; src && k <= thick && !border; k++ )
			{
				const int n[4][2] = { { x - k, y }, { x + k, y }, { x, y - k }, { x, y + k } };
				for( int j = 0; j < 4 && !border; j++ )
				{
					if( n[j][0] < 0 || n[j][1] < 0 || n[j][0] >= w || n[j][1] >= h )
						border = true;
					else
					{
						const byte *q = src + ( n[j][1] * w + n[j][0] ) * 4;
						border = !q[0] && !q[1] && !q[2];
					}
				}
			}

			for( int c = 0; c < 3; c++ )
			{
				if( border ) p[c] = (byte)bound( 0, line[c], 255 );
				else if( hasSolid ) p[c] = (byte)bound( 0, solid[c], 255 );
				else if( hasShade ) p[c] = (byte)( p[c] * bound( 0, shade[c], 255 ) / 255 );
			}
		}
	}
	free( src );
}

static void Radar_LoadMap( void )
{
	// reload when one of the color settings changes
	static char was[128];
	char now[128];
	V_snprintf( now, sizeof( now ), "%s|%s|%d|%s", gEngfuncs.pfnGetCvarString( "hud_radar_map_shadecolor" ),
		gEngfuncs.pfnGetCvarString( "hud_radar_map_solidcolor" ), (int)gEngfuncs.pfnGetCvarFloat( "hud_radar_map_outlinethickness" ),
		gEngfuncs.pfnGetCvarString( "hud_radar_map_outlinecolor" ));
	if( strcmp( was, now ))
	{
		V_strncpy( was, now, sizeof( was ));
		if( g_radarMap.ok )
			gRenderAPI.GL_FreeTexture( g_radarMap.tex );
		memset( &g_radarMap, 0, sizeof( g_radarMap ));
	}

''')
sub(R, "\tif( rgba )\n\t{\n\t\tchar tname[96];", "\tif( rgba )\n\t{\n\t\tRadar_Recolor( rgba, iw, ih );\n\t\tchar tname[96];")

# ------------------------------------------------------------------ chat
T = C + "saytext.cpp"
sub(T, "#define MAX_LINES\t5\n", "#define MAX_LINES\t12\n\nstatic int CSD_ChatMax( void )\n{\n"
       "\treturn (int)bound( 1.0f, gEngfuncs.pfnGetCvarFloat( \"hud_saytext_max\" ), (float)MAX_LINES );\n}\n")
sub(T, "\t// find an empty string slot\n\tint i;\n",
       "\t// CS-Droid: hud_saytext_max - make room first\n"
       "\twhile( g_szLineBuffer[CSD_ChatMax() - 1][0] )\n\t\tScrollTextUp();\n\n\t// find an empty string slot\n\tint i;\n")
sub(T, "Y_START -= (line_height * (MAX_LINES+1));", "Y_START -= (line_height * (CSD_ChatMax()+1));")
# the oldest message fades during its last second
sub(T, "\t\t// default color if not set\n\t\tDrawUtils::SetConsoleTextColor(g_ColorYellow[0], g_ColorYellow[1], g_ColorYellow[2]);\n",
'''		// CS-Droid: hud_saytext_fade
		static float csdFade;
		if( i == 0 )
			csdFade = gEngfuncs.pfnGetCvarFloat( "hud_saytext_fade" ) ? bound( 0.0f, flScrollTime - flTime, 1.0f ) : 1.0f;
		else if( g_szLineBuffer[i][0] != 2 && g_szLineBuffer[i][0] != ' ' )
			csdFade = 1.0f; // not a continuation of the oldest message
		const float f = csdFade;

		// default color if not set
		DrawUtils::SetConsoleTextColor(g_ColorYellow[0] * f, g_ColorYellow[1] * f, g_ColorYellow[2] * f);
''')
s = rd(T)
for a, b in (("(g_ColorYellow[0], g_ColorYellow[1], g_ColorYellow[2]);\n\t\t\t\t\t\tbreak;",
              "(g_ColorYellow[0] * f, g_ColorYellow[1] * f, g_ColorYellow[2] * f);\n\t\t\t\t\t\tbreak;"),
             ("(g_pflNameColors[i][0], g_pflNameColors[i][1], g_pflNameColors[i][2]);",
              "(g_pflNameColors[i][0] * f, g_pflNameColors[i][1] * f, g_pflNameColors[i][2] * f);"),
             ("(g_ColorGreen[0], g_ColorGreen[1], g_ColorGreen[2]);",
              "(g_ColorGreen[0] * f, g_ColorGreen[1] * f, g_ColorGreen[2] * f);")):
    if a not in s:
        raise SystemExit("gc-extras: chat color anchor %r" % a[:40])
    s = s.replace(a, b)
wr(T, s)

# ------------------------------------------------------------------ blood (engine draws it)
P = "xash3d-fwgs/engine/client/cl_tent.c"
sub(P, "/*\n==============\nR_BreakModel\n", r'''// CS-Droid: violence_vfxblood - particle blood in any color, with splats on nearby surfaces
static void CSD_BloodBits( const vec3_t org, short color, int count, float speed, float up, float life, ptype_t type )
{
	for( int i = 0; i < count; i++ )
	{
		particle_t *p = R_AllocParticle( NULL );
		if( !p ) return;

		for( int j = 0; j < 3; j++ )
		{
			p->org[j] = org[j] + COM_RandomFloat( -2.0f, 2.0f );
			p->vel[j] = COM_RandomFloat( -speed, speed );
		}
		p->vel[2] += up;
		p->color = color;
		p->type = type;
		p->die = cl.time + COM_RandomFloat( life * 0.5f, life );
	}
}

static void CSD_VfxBlood( const vec3_t org, int decalIndex, float size )
{
	int r = 145, g = 15, b = 15;
	sscanf( Cvar_VariableString( "violence_vfxblood_color" ), "%d %d %d", &r, &g, &b );
	const short color = R_LookupColor( bound( 0, r, 255 ), bound( 0, g, 255 ), bound( 0, b, 255 ));
	const float k = bound( 0.5f, size / 8.0f, Q_max( 1.0f, Cvar_VariableValue( "violence_vfxblood_burst_ratio" )));
	const int mist = (int)( bound( 0.0f, Cvar_VariableValue( "violence_vfxblood_mist" ), 8.0f ) * 24 * k );
	const int small = (int)( bound( 0.0f, Cvar_VariableValue( "violence_vfxblood_small" ), 8.0f ) * 6 * k );
	const int drops = (int)( bound( 0.0f, Cvar_VariableValue( "violence_vfxblood_drops" ), 8.0f ) * 8 * k );
	const int big = size > 12.0f ? (int)bound( 0.0f, Cvar_VariableValue( "violence_vfxblood_bigdrops" ), 16.0f ) : 0;
	const int splats = (int)( bound( 0.0f, Cvar_VariableValue( "violence_vfxblood_splat" ), 8.0f ) * k + 0.5f );

	CSD_BloodBits( org, color, mist, 24.0f, 8.0f, 0.4f, pt_slowgrav );
	CSD_BloodBits( org, color, small, 90.0f, 40.0f, 0.8f, pt_slowgrav );
	CSD_BloodBits( org, color, drops, 60.0f, 60.0f, 1.2f, pt_grav );
	CSD_BloodBits( org, color, big * 6, 130.0f, 90.0f, 1.6f, pt_grav );

	for( int i = 0; i < splats; i++ )
	{
		vec3_t end = Vec3( org );
		end[0] += COM_RandomFloat( -72.0f, 72.0f );
		end[1] += COM_RandomFloat( -72.0f, 72.0f );
		end[2] -= COM_RandomFloat( 0.0f, 96.0f );

		pmtrace_t trace = CL_TraceLine( (float *)org, end, PM_STUDIO_IGNORE );
		if( trace.fraction < 1.0f && !trace.allsolid )
			CL_DecalShoot( CL_DecalIndex( decalIndex ), 0, 0, trace.endpos, 0 );
	}
}

/*
==============
R_BreakModel
''')
sub(P, "\t\tif( cl_hide_blood.value ) break;\n\t\tR_BloodSprite( pos, color, modelIndex, decalIndex, scale );\n",
       "\t\tif( cl_hide_blood.value ) break;\n"
       "\t\tif( Cvar_VariableValue( \"violence_vfxblood\" ) != 0.0f )\n\t\t\tCSD_VfxBlood( pos, decalIndex, scale );\n"
       "\t\telse R_BloodSprite( pos, color, modelIndex, decalIndex, scale );\n")
print("ok gc extras")
PY
