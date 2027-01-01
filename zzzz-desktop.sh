#!/bin/bash
# Desktop parity: head names, crosshair recovery, radar rotation, smoke colour/density, menu switches.
# Run after the other scripts, from the directory holding cs16-client/.
set -e
python3 - <<'PY'
def sub(path, old, new):
    s = open(path, encoding='utf-8', errors='surrogateescape').read()
    assert s.count(old) >= 1, "anchor missing in %s: %s" % (path, old)
    open(path, 'w', encoding='utf-8', errors='surrogateescape').write(s.replace(old, new, 1))

A = 'cs16-client/cl_dll/ammo.cpp'
sub(A, 'CVAR_CREATE( "cl_crosshair_alpha", "1", FCVAR_ARCHIVE );',
       'CVAR_CREATE( "cl_crosshair_alpha", "1", FCVAR_ARCHIVE );\n\tCVAR_CREATE( "cl_crosshair_recoverytime_on_fps", "1", FCVAR_ARCHIVE );')
sub(A, 'm_flCrosshairDistance -= ( m_flCrosshairDistance * 0.013 + 0.1 );',
       '''// 1: recover a step per frame (classic). 0: same speed at any FPS, as at 100 FPS
		float step = 1.0f;
		if( !gEngfuncs.pfnGetCvarFloat( "cl_crosshair_recoverytime_on_fps" ))
			step = min( max( (float)gHUD.m_flTimeDelta * 100.0f, 0.0f ), 10.0f );
		m_flCrosshairDistance -= ( m_flCrosshairDistance * 0.013 + 0.1 ) * step;''')

H = 'cs16-client/cl_dll/hud_redraw.cpp'
sub(H, 'int CHud :: Redraw( float flTime, int intermission )', '''// Names above players: teammates while alive, everyone while spectating
static void CSD_HeadNames( void )
{
	static cvar_t *cv = gEngfuncs.pfnRegisterVariable( "hud_headname", "1", FCVAR_ARCHIVE );
	cl_entity_t *local = gEngfuncs.GetLocalPlayer();
	if( !cv->value || !local )
		return;
	const int me = local->index;
	if( me < 1 || me > MAX_PLAYERS )
		return;
	const bool spec = g_iUser1 != 0;

	for( int i = 1; i <= MAX_PLAYERS; i++ )
	{
		cl_entity_t *e = gEngfuncs.GetEntityByIndex( i );
		if( i == me || !e || !e->player || e->curstate.messagenum < local->curstate.messagenum )
			continue;
		if( g_PlayerExtraInfo[i].dead || ( e->curstate.effects & EF_NODRAW ))
			continue;
		if( spec ? i == g_iUser2 : g_PlayerExtraInfo[i].teamnumber != g_PlayerExtraInfo[me].teamnumber )
			continue;

		hud_player_info_t info;
		gEngfuncs.pfnGetPlayerInfo( i, &info );
		if( !info.name || !info.name[0] )
			continue;

		vec3_t org = e->origin, screen;
		org.z += 45;
		if( gEngfuncs.pTriAPI->WorldToScreen( org, screen ))
			continue; // behind the camera

		int w, h;
		gEngfuncs.pfnDrawConsoleStringLen( info.name, &w, &h );
		const int x = (int)(( 1.0f + screen[0] ) * ScreenWidth * 0.5f ) - w / 2;
		const int y = (int)(( 1.0f - screen[1] ) * ScreenHeight * 0.5f ) - h;
		if( g_PlayerExtraInfo[i].teamnumber == 1 )
			gEngfuncs.pfnDrawSetTextColor( 1.0f, 0.25f, 0.25f );
		else
			gEngfuncs.pfnDrawSetTextColor( 0.6f, 0.8f, 1.0f );
		gEngfuncs.pfnDrawConsoleString( x, y, info.name );
	}
}

int CHud :: Redraw( float flTime, int intermission )''')
s = open(H, encoding='utf-8', errors='surrogateescape').read()
head, body = s.split('int CHud :: Redraw( float flTime, int intermission )', 1)
end = body.index('\n}\n')
fn = body[:end]
k = fn.rindex('return ')
fn = fn[:k] + 'if( !intermission && m_pCvarDraw->value )\n\t\tCSD_HeadNames();\n\n\t' + fn[k:]
open(H, 'w', encoding='utf-8', errors='surrogateescape').write(head + 'int CHud :: Redraw( float flTime, int intermission )' + fn + body[end:])

# --- radar rotation, smoke colour / density, menu switches ---
R = 'cs16-client/cl_dll/hud/radar.cpp'
sub(R, 'cl_radartype = CVAR_CREATE( "cl_radartype", "0", FCVAR_ARCHIVE );',
       'cl_radartype = CVAR_CREATE( "cl_radartype", "0", FCVAR_ARCHIVE );\n\tCVAR_CREATE( "hud_radar_rotate", "1", FCVAR_ARCHIVE );')
sub(R, 'DEG2RAD( vAngles.y - RAD2DEG',
       'DEG2RAD(( gEngfuncs.pfnGetCvarFloat( "hud_radar_rotate" ) ? vAngles.y : 90.0f ) - RAD2DEG')

M = 'cs16-client/3rdparty/mainui_cpp/menus/AdvancedControls.cpp'
sub(M, 'sway, bob, health, money;', 'sway, bob, health, money, headnames, rotate, recover;')
sub(M, 'money.LinkCvar( "scoreboard_showmoney" );', '''money.LinkCvar( "scoreboard_showmoney" );
	headnames.LinkCvar( "hud_headname" );
	rotate.LinkCvar( "hud_radar_rotate" );
	recover.LinkCvar( "cl_crosshair_recoverytime_on_fps" );''')
sub(M, 'money.WriteCvar();', 'money.WriteCvar();\n\theadnames.WriteCvar();\n\trotate.WriteCvar();\n\trecover.WriteCvar();')
sub(M, 'AddItem( money );', '''AddItem( money );

	headnames.SetNameAndStatus( L( "Head names" ), L( "Show names above players" ));
	headnames.SetCoord( 480, 460 );
	rotate.SetNameAndStatus( L( "Rotate radar" ), L( "Radar turns with your view" ));
	rotate.SetCoord( 480, 510 );
	recover.SetNameAndStatus( L( "FPS-based recovery" ), L( "Crosshair recovery depends on FPS" ));
	recover.SetCoord( 480, 560 );
	AddItem( headnames );
	AddItem( rotate );
	AddItem( recover );''')
sub(R, 'const float yaw = DEG2RAD( gHUD.m_vecAngles.y );',
       'const float yaw = DEG2RAD( gEngfuncs.pfnGetCvarFloat( "hud_radar_rotate" ) ? gHUD.m_vecAngles.y : 90.0f );')

# --- colour boost: csd_vibrance (1 = original), applied as textures load ---
G = 'xash3d-fwgs/ref/gl/gl_image.c'
sub(G, 'static qboolean GL_UploadTexture( gl_texture_t *tex, rgbdata_t *pic )\n{', '''static void CSD_Vibrance( rgbdata_t *pic )
{
	static cvar_t *cv;
	int step, k, c;
	size_t i, n;

	if( !cv )
		cv = gEngfuncs.Cvar_Get( "csd_vibrance", "1", FCVAR_ARCHIVE, "texture colour boost, 1 = original" );
	if( !cv || cv->value == 1.0f || !pic->buffer )
		return;

	if( pic->type == PF_RGBA_32 || pic->type == PF_BGRA_32 ) step = 4;
	else if( pic->type == PF_RGB_24 || pic->type == PF_BGR_24 ) step = 3;
	else return;

	k = (int)( bound( 0.0f, cv->value, 2.5f ) * 256.0f );
	n = pic->size / step;

	for( i = 0; i < n; i++ )
	{
		byte *p = pic->buffer + i * step;
		int grey = ( p[0] + 2 * p[1] + p[2] ) >> 2; // same for RGB and BGR

		for( c = 0; c < 3; c++ )
			p[c] = bound( 0, grey + (( p[c] - grey ) * k ) / 256, 255 );
	}
}

static qboolean GL_UploadTexture( gl_texture_t *tex, rgbdata_t *pic )
{''')
sub(G, '\tGL_ProcessImage( tex, pic );\n\n\tif( !GL_UploadTexture', '\tGL_ProcessImage( tex, pic );\n\tCSD_Vibrance( pic );\n\n\tif( !GL_UploadTexture')

# --- shadow strength: csd_shadows (1 = map lighting, 0 = full bright) ---
sub('xash3d-fwgs/ref/gl/gl_rsurf.c', '\t\t\tdst[3] = 255;\n\t\t}\n\t}\n}\n', """\t\t\tstatic cvar_t *shadows;

			if( !shadows )
				shadows = gEngfuncs.Cvar_Get( "csd_shadows", "0.4", FCVAR_ARCHIVE, "map shadow strength, 0 = full bright, 1 = original" );

			if( shadows && shadows->value < 1.0f && !turb )
			{
				// with overbright, 128 shows a texture at its own brightness
				const int flat = gl_overbright.value ? 128 : 255;
				const float k = bound( 0.0f, shadows->value, 1.0f );

				for( int i = 0; i < 3; i++ )
					dst[i] = flat + (int)(( dst[i] - flat ) * k );
			}
			dst[3] = 255;
		}
	}
}
""")

PY

# --- smoke: port of CS2 Smoke AMXX v1.23b by skuny (GPL-3.0) ---
cat > cs16-client/cl_dll/volumetric_smoke.cpp <<'CSD_SMOKE_EOF'
// Cloud settings, sprite and bullet-hole frame tables ported from "CS2 Smoke AMXX CS 1.6" v1.23b
// by skuny (GPL-3.0). CS-Droid: CS2-style smoke. cl_volumetricfog 1 (needs sv_cheats 1).
// The smoke flood-fills the space around the grenade, so walls hold it and doorways let it
// through. Bullets cut holes that close again, explosions clear it for a moment.
#include "hud.h"
#include "cl_util.h"
#include "const.h"
#include "com_model.h"
#include "cvardef.h"
#include "triangleapi.h"
#include "event_api.h"
#include "pm_defs.h"
#include <math.h>
#include <string.h>
#include <stdlib.h>

extern vec3_t v_origin, v_angles;
extern float g_flRoundTime;

#define CELL 46.0f
#define RADIUS 176.0f		// CS:GO / CS2 smoke radius
#define MAX_CELLS 64		// about the volume of that smoke on open ground
#define GX 21
#define GZ 10
#define GZ0 4			// cells below the grenade
#define MAX_CLOUDS 8
#define LIFETIME 21.0f
#define GROW_TIME 1.45f
#define SMOKE_FADE 2.0f

struct smokecell_t
{
	Vector pos;
	float delay;			// when it appears
	float half;			// half size of its sprite
	float clearAt, hold, back;	// cut out by a bullet or a blast
	int seed;
};

#define MAX_RAYS 16
#define HOLE_HOLD 0.45f
#define HOLE_REFILL 0.95f

struct smokeray_t { Vector a, b; float time; };
static smokeray_t rays[MAX_RAYS];
static int nextRay;

static const int maskGrid[4] = { 5, 11, 11, 7 };
static const float maskStep[4] = { 30.0f, 12.0f, 12.0f, 20.0f };
static const unsigned char maskFrame[4][169] = {
	{0,0,6,0,0,0,7,8,9,0,10,11,12,13,14,0,15,16,17,0,0,0,18,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0},
	{0,0,0,19,20,21,22,23,0,0,0,0,0,24,25,26,27,28,29,30,0,0,0,31,32,33,34,35,36,37,38,39,0,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,64,65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,80,81,82,83,84,85,86,87,88,89,90,91,92,93,94,0,95,96,97,98,99,100,101,102,103,0,0,0,104,105,106,107,108,109,110,0,0,0,0,0,111,112,113,114,115,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0},
	{0,0,0,116,117,118,119,120,0,0,0,0,0,121,122,123,124,125,126,127,0,0,0,128,129,130,131,132,133,134,135,136,0,137,138,139,140,141,142,143,144,145,146,147,148,149,150,151,152,153,154,155,156,157,158,159,160,161,162,163,164,165,166,167,168,169,170,171,172,173,174,175,176,177,178,179,180,181,182,183,184,185,186,187,188,189,190,191,0,192,193,194,195,196,197,198,199,200,0,0,0,201,202,203,204,205,206,207,0,0,0,0,0,208,209,210,211,212,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0},
	{0,0,213,214,215,0,0,0,216,217,218,219,220,0,221,222,223,224,225,226,227,228,229,230,231,232,233,234,235,236,237,238,239,240,241,0,242,243,244,245,246,0,0,0,247,248,249,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0},
};

struct smokecloud_t
{
	bool used;
	float start;
	int count;
	smokecell_t cells[MAX_CELLS];
};

static smokecloud_t clouds[MAX_CLOUDS];
static cvar_t *cv_smoke;

static bool Enabled()
{
	return cv_smoke && cv_smoke->value != 0.0f;
}

static bool Blocked( const Vector &from, const Vector &to )
{
	pmtrace_t tr;

	gEngfuncs.pEventAPI->EV_SetTraceHull( 2 );
	gEngfuncs.pEventAPI->EV_PlayerTrace( (float *)&from.x, (float *)&to.x, PM_WORLD_ONLY, -1, &tr );

	return tr.startsolid || tr.allsolid || tr.fraction < 1.0f;
}

// cheaper to reach = filled sooner: smoke spreads wide and settles before it rises
static float Cost( int x, int y, int z )
{
	float h = z > 0 ? z * 1.25f : z * 0.8f;

	return sqrtf( x * x + y * y + h * h ) * CELL;
}

static void Fill( smokecloud_t *c, const Vector &origin )
{
	static unsigned char seen[GX][GX][GZ];
	static struct node_t { int x, y, z; float cost; } open[GX * GX * GZ];
	const int mid = GX / 2;
	const Vector base = origin + Vector( 0, 0, 20 );
	int n = 0;

	memset( seen, 0, sizeof( seen ));
	open[n++] = { 0, 0, 0, 0.0f };
	seen[mid][mid][GZ0] = 1;
	c->count = 0;

	while( n > 0 && c->count < MAX_CELLS )
	{
		int best = 0;

		for( int i = 1; i < n; i++ )
		{
			if( open[i].cost < open[best].cost )
				best = i;
		}

		const node_t cur = open[best];
		open[best] = open[--n];

		smokecell_t *s = &c->cells[c->count++];
		s->pos = base + Vector( cur.x * CELL, cur.y * CELL, cur.z * CELL );
		s->delay = cur.cost;
		s->clearAt = -100.0f;
		s->hold = s->back = 0.0f;
		s->seed = gEngfuncs.pfnRandomLong( 0, 10000 );
		s->half = 64.0f * 1.03f;

		static const int dir[6][3] = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } };

		for( int d = 0; d < 6; d++ )
		{
			// a smaller sprite next to a wall, so it doesn't show on the other side
			if( d < 4 && Blocked( s->pos, s->pos + Vector( dir[d][0] * CELL, dir[d][1] * CELL, 0.0f )))
				s->half = 40.0f;

			int x = cur.x + dir[d][0], y = cur.y + dir[d][1], z = cur.z + dir[d][2];

			if( abs( x ) > mid || abs( y ) > mid || z < -GZ0 || z >= GZ - GZ0 )
				continue;

			if( seen[x + mid][y + mid][z + GZ0] )
				continue;

			float cost = Cost( x, y, z );

			if( z * CELL > 100.0f ) // the cloud is 144 units high
				continue;

			if( cost > RADIUS || Blocked( s->pos, base + Vector( x * CELL, y * CELL, z * CELL )))
				continue;

			seen[x + mid][y + mid][z + GZ0] = 1;
			open[n++] = { x, y, z, cost };
		}
	}

	// turn the costs into appear times, the farthest cell last
	float last = c->cells[c->count - 1].delay;

	for( int i = 0; i < c->count; i++ )
		c->cells[i].delay = last > 0.0f ? c->cells[i].delay / last * GROW_TIME : 0.0f;
}

// how much of a cell is there right now, 0 - 1
static float Density( const smokecloud_t *c, const smokecell_t *s, float now )
{
	float age = now - c->start - s->delay;

	if( age <= 0.0f )
		return 0.0f;

	float d = age < 0.35f ? age / 0.35f : 1.0f;
	float left = c->start + LIFETIME - now;

	if( left < SMOKE_FADE )
		d *= left > 0.0f ? left / SMOKE_FADE : 0.0f;

	float t = now - s->clearAt - s->hold;

	if( t < 0.0f )
		return 0.0f;
	if( t < s->back )
		d *= t / s->back;

	return d;
}

static bool Alive( smokecloud_t *c, float now )
{
	// gone after its time, on a new round and on a new map
	if( c->used && ( now > c->start + LIFETIME || now < c->start || ( g_flRoundTime > 0.0f && c->start < g_flRoundTime )))
		c->used = false;

	return c->used;
}

static void Clear( smokecell_t *s, float now, float hold, float back )
{
	if( now + hold + back >= s->clearAt + s->hold + s->back )
	{
		s->clearAt = now;
		s->hold = hold;
		s->back = back;
	}
}

bool CSD_SmokeSpawn( const float *origin )
{
	if( !Enabled( ))
		return false;

	float now = gEngfuncs.GetClientTime();
	smokecloud_t *c = &clouds[0];

	for( int i = 0; i < MAX_CLOUDS; i++ )
	{
		if( !Alive( &clouds[i], now ))
		{
			c = &clouds[i];
			break;
		}
		if( clouds[i].start < c->start )
			c = &clouds[i];
	}

	c->used = true;
	c->start = now;
	Fill( c, Vector( origin[0], origin[1], origin[2] ));
	return true;
}

bool CSD_SmokeEnabled()
{
	return Enabled();
}

void CSD_SmokeBullet( const float *start, const float *end )
{
	float now = gEngfuncs.GetClientTime();
	Vector a( start[0], start[1], start[2] ), ab = Vector( end[0], end[1], end[2] ) - a;
	float len2 = DotProduct( ab, ab );

	if( !Enabled() || len2 < 1.0f )
		return;

	rays[nextRay] = { a, a + ab, now };
	nextRay = ( nextRay + 1 ) % MAX_RAYS;
}

// the engine runs this for every explosion
static void SmokeBlast()
{
	if( gEngfuncs.Cmd_Argc() < 4 || !Enabled( ))
		return;

	float now = gEngfuncs.GetClientTime();
	Vector org( atof( gEngfuncs.Cmd_Argv( 1 )), atof( gEngfuncs.Cmd_Argv( 2 )), atof( gEngfuncs.Cmd_Argv( 3 )));

	for( int i = 0; i < MAX_CLOUDS; i++ )
	{
		if( !Alive( &clouds[i], now ))
			continue;

		for( int j = 0; j < clouds[i].count; j++ )
		{
			if(( clouds[i].cells[j].pos - org ).Length() < 125.0f )
				Clear( &clouds[i].cells[j], now, LIFETIME, 1.0f );	// stays cleared
		}
	}
}

struct smokedraw_t
{
	const smokecell_t *cell;
	float dist, alpha;
};

static int Farther( const void *a, const void *b )
{
	float d = ((const smokedraw_t *)b)->dist - ((const smokedraw_t *)a)->dist;

	return d > 0.0f ? 1 : ( d < 0.0f ? -1 : 0 );
}

// frame of the atlas that has a hole where the newest bullet passes this puff
static int HoleFrame( const Vector &p, float scale, const Vector &fwd, const Vector &right, const Vector &up, float now, int base )
{
	for( int k = 1; k <= MAX_RAYS; k++ )
	{
		const smokeray_t *r = &rays[( nextRay - k + MAX_RAYS ) % MAX_RAYS];
		float age = now - r->time;

		if( r->time <= 0.0f || age < 0.0f || age > HOLE_HOLD + HOLE_REFILL )
			continue;

		Vector ab = r->b - r->a;
		float den = DotProduct( ab, fwd );
		float t = fabs( den ) > 1.0f ? DotProduct( p - r->a, fwd ) / den : DotProduct( p - r->a, ab ) / DotProduct( ab, ab );

		if( t < 0.0f || t > 1.0f )
			continue;

		Vector d = r->a + ab * t - p;
		float u = DotProduct( d, right ) / scale, v = -DotProduct( d, up ) / scale;
		int stage = age < HOLE_HOLD ? 2 : ( age < HOLE_HOLD + HOLE_REFILL * 0.5f ? 1 : 0 );
		int n = maskGrid[stage];
		int ix = (int)floorf( u / maskStep[stage] + ( n - 1 ) * 0.5f + 0.5f );
		int iy = (int)floorf( v / maskStep[stage] + ( n - 1 ) * 0.5f + 0.5f );

		if( ix < 0 || iy < 0 || ix >= n || iy >= n )
			continue;

		if( maskFrame[stage][iy * n + ix] )
			return maskFrame[stage][iy * n + ix];
	}

	return base;
}

void CSD_SmokeDraw()
{
	static smokedraw_t list[MAX_CLOUDS * MAX_CELLS];
	float now = gEngfuncs.GetClientTime();
	int n = 0;

	if( !Enabled( ))
		return;

	for( int i = 0; i < MAX_CLOUDS; i++ )
	{
		if( !Alive( &clouds[i], now ))
			continue;

		for( int j = 0; j < clouds[i].count; j++ )
		{
			const smokecell_t *s = &clouds[i].cells[j];
			float dist = ( s->pos - Vector( v_origin )).Length();
			float alpha = Density( &clouds[i], s, now );

			// sprites in your face fade out, the screen tint takes over there
			if( dist < 56.0f )
				alpha *= dist > 16.0f ? ( dist - 16.0f ) / 40.0f : 0.0f;

			if( alpha > 0.01f )
				list[n++] = { s, dist, alpha };
		}
	}

	static HSPRITE smokeSprite;
	smokeSprite = gEngfuncs.pfnSPR_Load( "sprites/csd_smoke.spr" );
	model_t *puff = smokeSprite ? (model_t *)gEngfuncs.GetSpritePointer( smokeSprite ) : NULL;

	if( !n || !puff || !gEngfuncs.pTriAPI->SpriteTexture( puff, 0 ))
		return;

	qsort( list, n, sizeof( list[0] ), Farther );

	Vector forward, right, up;
	AngleVectors( v_angles, forward, right, up );

	gEngfuncs.pTriAPI->RenderMode( kRenderTransTexture );
	gEngfuncs.pTriAPI->CullFace( TRI_NONE );

	for( int i = 0; i < n; i++ )
	{
		const smokecell_t *s = list[i].cell;
		float grow = 0.6f + 0.4f * list[i].alpha;
		// no spin: the hole frames must stay upright
		float half = s->half * grow;
		Vector r = right * half;
		Vector u = up * half;
		Vector p = s->pos + Vector( sinf( now * 0.5f + s->seed ) * 3.0f, cosf( now * 0.4f + s->seed ) * 3.0f, 0.0f );
		float shade = ( 167 + s->seed % 14 ) / 255.0f;

		// 150 150 150 keeps the original grey
		int c[3] = { 150, 150, 150 };
		sscanf( gEngfuncs.pfnGetCvarString( "cl_smokegren_color" ), "%d %d %d", &c[0], &c[1], &c[2] );
		float a = 0.95f * list[i].alpha;
		if( gEngfuncs.pfnGetCvarFloat( "cl_smokegren_full_density" ) && list[i].dist >= 56.0f )
			a = 1.0f;
		gEngfuncs.pTriAPI->Color4f( min( max( shade * c[0] / 150.0f, 0.0f ), 1.0f ),
			min( max( shade * c[1] / 150.0f, 0.0f ), 1.0f ), min( max( shade * c[2] / 150.0f, 0.0f ), 1.0f ), a );
		// frames 0-5 and 250-253 are the slowly moving body
		int phase = (int)( now * 5.0f + s->seed ) % 10;
		int frame = phase < 6 ? phase : 250 + phase - 6;
		if( !gEngfuncs.pTriAPI->SpriteTexture( puff, HoleFrame( p, half / 64.0f, forward, right, up, now, frame )))
			continue;
		gEngfuncs.pTriAPI->Begin( TRI_QUADS );
		Vector v;
		v = p - r + u; gEngfuncs.pTriAPI->TexCoord2f( 0, 0 ); gEngfuncs.pTriAPI->Vertex3f( v.x, v.y, v.z );
		v = p + r + u; gEngfuncs.pTriAPI->TexCoord2f( 1, 0 ); gEngfuncs.pTriAPI->Vertex3f( v.x, v.y, v.z );
		v = p + r - u; gEngfuncs.pTriAPI->TexCoord2f( 1, 1 ); gEngfuncs.pTriAPI->Vertex3f( v.x, v.y, v.z );
		v = p - r - u; gEngfuncs.pTriAPI->TexCoord2f( 0, 1 ); gEngfuncs.pTriAPI->Vertex3f( v.x, v.y, v.z );
		gEngfuncs.pTriAPI->End();
	}

	gEngfuncs.pTriAPI->RenderMode( kRenderNormal );
}

// grey screen while your head is inside the smoke; drawn under the HUD
void CSD_SmokeOverlay()
{
	float now = gEngfuncs.GetClientTime();
	float most = 0.0f;

	if( !Enabled( ))
		return;

	for( int i = 0; i < MAX_CLOUDS; i++ )
	{
		if( !Alive( &clouds[i], now ))
			continue;

		for( int j = 0; j < clouds[i].count; j++ )
		{
			Vector d = clouds[i].cells[j].pos - Vector( v_origin );

			if( fabsf( d.x ) < 22.0f && fabsf( d.y ) < 22.0f && fabsf( d.z ) < 22.0f )
			{
				float a = Density( &clouds[i], &clouds[i].cells[j], now );

				if( a > most )
					most = a;
			}
		}
	}

	if( most > 0.01f )
		gEngfuncs.pfnFillRGBABlend( 0, 0, ScreenWidth, ScreenHeight, 172, 172, 172, (int)( 245 * most ));
}

void CSD_SmokeInit()
{
	// FCVAR_CHEAT: the engine refuses it without sv_cheats and resets it when cheats go off
	gEngfuncs.pfnRegisterVariable( "cl_smokegren_color", "150 150 150", FCVAR_ARCHIVE );
	gEngfuncs.pfnRegisterVariable( "cl_smokegren_full_density", "0", FCVAR_ARCHIVE );
	cv_smoke = gEngfuncs.pfnRegisterVariable( "cl_volumetricfog", "0", 1 << 15 );
	gEngfuncs.pfnAddCommand( "csd_smoke_blast", SmokeBlast );
}
CSD_SMOKE_EOF
python3 - <<'PY'
import zipfile
z = zipfile.ZipFile('xash3d-fwgs/android/app/src/main/assets/valve/extras.pk3', 'a', zipfile.ZIP_DEFLATED)
if 'sprites/csd_smoke.spr' not in z.namelist():
    z.write('overlay/csd_smoke.spr', 'sprites/csd_smoke.spr')
z.close()
PY
