// CS-Droid: CS2-style smoke. cl_volumetricfog 1 (needs sv_cheats 1).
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

#define CELL 32.0f
#define RADIUS 144.0f		// CS:GO / CS2 smoke radius
#define MAX_CELLS 160		// about the volume of that smoke on open ground
#define GX 21
#define GZ 10
#define GZ0 4			// cells below the grenade
#define MAX_CLOUDS 8
#define LIFETIME 18.0f
#define GROW_TIME 1.0f
#define SMOKE_FADE 2.0f

struct smokecell_t
{
	Vector pos;
	float delay;			// when it appears
	float half;			// half size of its sprite
	float clearAt, hold, back;	// cut out by a bullet or a blast
	int seed;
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
		s->half = 34.0f;

		static const int dir[6][3] = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } };

		for( int d = 0; d < 6; d++ )
		{
			// a smaller sprite next to a wall, so it doesn't show on the other side
			if( d < 4 && Blocked( s->pos, s->pos + Vector( dir[d][0] * CELL, dir[d][1] * CELL, 0.0f )))
				s->half = 22.0f;

			int x = cur.x + dir[d][0], y = cur.y + dir[d][1], z = cur.z + dir[d][2];

			if( abs( x ) > mid || abs( y ) > mid || z < -GZ0 || z >= GZ - GZ0 )
				continue;

			if( seen[x + mid][y + mid][z + GZ0] )
				continue;

			float cost = Cost( x, y, z );

			if( cost > RADIUS * 1.9f || Blocked( s->pos, base + Vector( x * CELL, y * CELL, z * CELL )))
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

	for( int i = 0; i < MAX_CLOUDS; i++ )
	{
		if( !Alive( &clouds[i], now ))
			continue;

		for( int j = 0; j < clouds[i].count; j++ )
		{
			smokecell_t *s = &clouds[i].cells[j];
			float t = DotProduct( s->pos - a, ab ) / len2;

			t = t < 0.0f ? 0.0f : ( t > 1.0f ? 1.0f : t );

			if(( s->pos - ( a + ab * t )).Length() < 38.0f )
				Clear( s, now, 0.45f, 0.45f );	// closed again in under a second
		}
	}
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
			if(( clouds[i].cells[j].pos - org ).Length() < 170.0f )
				Clear( &clouds[i].cells[j], now, 2.0f, 1.0f );	// about 3 seconds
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

	model_t *puff = (model_t *)gEngfuncs.GetSpritePointer( gHUD.m_hGasPuff );

	if( !n || !puff || !gEngfuncs.pTriAPI->SpriteTexture( puff, 0 ))
		return;

	qsort( list, n, sizeof( list[0] ), Farther );

	Vector forward, right, up;
	AngleVectors( v_angles, forward, right, up );

	gEngfuncs.pTriAPI->RenderMode( kRenderTransAlpha );
	gEngfuncs.pTriAPI->CullFace( TRI_NONE );

	for( int i = 0; i < n; i++ )
	{
		const smokecell_t *s = list[i].cell;
		float grow = 0.6f + 0.4f * list[i].alpha;
		float spin = s->seed + now * (( s->seed & 1 ) ? 0.12f : -0.12f );
		Vector r = ( right * cosf( spin ) + up * sinf( spin )) * ( s->half * grow );
		Vector u = ( up * cosf( spin ) - right * sinf( spin )) * ( s->half * grow );
		Vector p = s->pos + Vector( sinf( now * 0.5f + s->seed ) * 3.0f, cosf( now * 0.4f + s->seed ) * 3.0f, 0.0f );
		float shade = ( 165 + s->seed % 20 ) / 255.0f;

		gEngfuncs.pTriAPI->Color4f( shade, shade, shade, 0.95f * list[i].alpha );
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
	cv_smoke = gEngfuncs.pfnRegisterVariable( "cl_volumetricfog", "0", 1 << 15 );
	gEngfuncs.pfnAddCommand( "csd_smoke_blast", SmokeBlast );
}
