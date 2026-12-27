#!/bin/bash
# Round radar, step 2: the map picture behind the dots (cl_radartype 2).
# Uses overviews/<map>.txt + .bmp (official maps ship them; your auto-overview makes the rest).
# Run from the directory holding cs16-client/, after patch.sh and custom-radar.sh.
python3 - <<'PY'
p = "cs16-client/cl_dll/hud/radar.cpp"
s = open(p, newline="").read()
nl = "\r\n" if "\r\n" in s else "\n"
s = s.replace("\r\n", "\n")
if "g_radarMap" in s:
    raise SystemExit(0)

def need(a):
    if s.count(a) != 1:
        print("WARN radar-map: skipped (anchor not found: %s)" % a[:60]); raise SystemExit(0)

TOP = r'''// CS-Droid: map picture for the round radar
struct RadarMapInfo
{
	char name[64];
	int tex;
	bool ok;
	float zoom, ox, oy;
	int rotated;
	int retry;
};
static RadarMapInfo g_radarMap;

static void Radar_ResetMap( void )
{
	// the engine frees textures on level change, so just forget the handle
	memset( &g_radarMap, 0, sizeof( g_radarMap ));
}

'''
need("static byte\tr_RadarCross[8][8] =")
s = s.replace("static byte\tr_RadarCross[8][8] =", TOP + "static byte\tr_RadarCross[8][8] =", 1)

need("\tbUseRenderAPI = g_iXash && InitBuiltinTextures();\n")
s = s.replace("\tbUseRenderAPI = g_iXash && InitBuiltinTextures();\n",
              "\tbUseRenderAPI = g_iXash && InitBuiltinTextures();\n\tRadar_ResetMap();\n", 1)

HELP = r'''
static void Radar_LoadMap( void )
{
	const char *lvl = gEngfuncs.pfnGetLevelName();
	char base[64], path[128], image[128];
	const char *a, *b;
	int len = 0;

	if( !lvl || !lvl[0] )
		return;

	a = strrchr( lvl, '/' );
	a = a ? a + 1 : lvl;
	b = strrchr( a, '.' );
	V_strncpy( base, a, sizeof( base ));
	if( b && (size_t)( b - a ) < sizeof( base ))
		base[b - a] = 0;

	if( !strcmp( base, g_radarMap.name ))
	{
		// no picture yet: look again every few seconds (an overview may just have been made)
		if( g_radarMap.ok || ++g_radarMap.retry < 180 )
			return;
	}

	memset( &g_radarMap, 0, sizeof( g_radarMap ));
	V_strncpy( g_radarMap.name, base, sizeof( g_radarMap.name ));
	V_snprintf( image, sizeof( image ), "overviews/%s.bmp", base );
	g_radarMap.zoom = 1.0f;

	V_snprintf( path, sizeof( path ), "overviews/%s.txt", base );
	char *file = (char *)gEngfuncs.COM_LoadFile( path, 5, &len );
	if( !file )
		return;

	char *text = (char *)malloc( len + 1 );
	if( !text )
	{
		gEngfuncs.COM_FreeFile( file );
		return;
	}
	memcpy( text, file, len );
	text[len] = 0;
	gEngfuncs.COM_FreeFile( file );

	bool gotImage = false;
	char tok[128];
	const char *p = text;
	int n = 0;

	while( sscanf( p, "%127s%n", tok, &n ) == 1 )
	{
		p += n;

		if( !stricmp( tok, "ZOOM" ))
			sscanf( p, "%f%n", &g_radarMap.zoom, &n );
		else if( !stricmp( tok, "ORIGIN" ))
		{
			float oz;
			sscanf( p, "%f %f %f%n", &g_radarMap.ox, &g_radarMap.oy, &oz, &n );
		}
		else if( !stricmp( tok, "ROTATED" ))
			sscanf( p, "%d%n", &g_radarMap.rotated, &n );
		else if( !stricmp( tok, "IMAGE" ) && !gotImage )
		{
			char img[128];
			if( sscanf( p, " \"%127[^\"]\"%n", img, &n ) == 1 )
			{
				V_strncpy( image, img, sizeof( image ));
				gotImage = true;
			}
		}
		else
			n = 0;

		p += n;
	}

	free( text );

	if( g_radarMap.zoom < 0.0f )
		g_radarMap.zoom = -g_radarMap.zoom;

	if( g_radarMap.zoom < 0.01f )
		return;

	g_radarMap.tex = gRenderAPI.GL_LoadTexture( image, NULL, 0, TF_NOMIPMAP | TF_CLAMP );
	g_radarMap.ok = g_radarMap.tex != 0;
}

static void Radar_TriUV( float x1, float y1, float u1, float v1, float x2, float y2, float u2, float v2,
	float x3, float y3, float u3, float v3, int a )
{
	gEngfuncs.pTriAPI->Color4ub( 255, 255, 255, a );
	gEngfuncs.pTriAPI->Begin( TRI_TRIANGLES );
	gEngfuncs.pTriAPI->TexCoord2f( u1, v1 );
	gEngfuncs.pTriAPI->Vertex3f( x1, y1, 0 );
	gEngfuncs.pTriAPI->TexCoord2f( u2, v2 );
	gEngfuncs.pTriAPI->Vertex3f( x2, y2, 0 );
	gEngfuncs.pTriAPI->TexCoord2f( u3, v3 );
	gEngfuncs.pTriAPI->Vertex3f( x3, y3, 0 );
	gEngfuncs.pTriAPI->End();
}

// the picture only where it exists: the triangle is cut to the 0..1 picture area, so nothing
// is smeared beyond the picture edge
struct RadarVtx { float x, y, u, v; };

static int Radar_ClipEdge( const RadarVtx *in, int n, RadarVtx *out, bool useV, float edge, float sign )
{
	int m = 0;

	for( int i = 0; i < n; i++ )
	{
		const RadarVtx &a = in[i], &b = in[( i + 1 ) % n];
		float da = sign * (( useV ? a.v : a.u ) - edge );
		float db = sign * (( useV ? b.v : b.u ) - edge );

		if( da >= 0.0f )
			out[m++] = a;

		if(( da >= 0.0f ) != ( db >= 0.0f ))
		{
			float t = da / ( da - db );
			out[m].x = a.x + ( b.x - a.x ) * t;
			out[m].y = a.y + ( b.y - a.y ) * t;
			out[m].u = a.u + ( b.u - a.u ) * t;
			out[m].v = a.v + ( b.v - a.v ) * t;
			m++;
		}
	}

	return m;
}

static void Radar_TriUVClip( float x1, float y1, float u1, float v1, float x2, float y2, float u2, float v2,
	float x3, float y3, float u3, float v3, int a )
{
	RadarVtx p[16], q[16];
	int n = 3;

	p[0].x = x1; p[0].y = y1; p[0].u = u1; p[0].v = v1;
	p[1].x = x2; p[1].y = y2; p[1].u = u2; p[1].v = v2;
	p[2].x = x3; p[2].y = y3; p[2].u = u3; p[2].v = v3;

	n = Radar_ClipEdge( p, n, q, false, 0.0f, 1.0f );
	if( n >= 3 ) n = Radar_ClipEdge( q, n, p, false, 1.0f, -1.0f );
	if( n >= 3 ) n = Radar_ClipEdge( p, n, q, true, 0.0f, 1.0f );
	if( n >= 3 ) n = Radar_ClipEdge( q, n, p, true, 1.0f, -1.0f );

	for( int i = 1; i + 1 < n; i++ )
		Radar_TriUV( p[0].x, p[0].y, p[0].u, p[0].v, p[i].x, p[i].y, p[i].u, p[i].v, p[i + 1].x, p[i + 1].y, p[i + 1].u, p[i + 1].v, a );
}

// screen point on the radar -> position in the overview picture
static void Radar_MapUV( float px, float py, float cx, float cy, float k, const Vector &me,
	float fx, float fy, float rx, float ry, float *u, float *v )
{
	float right = ( px - cx ) / k;
	float fwd = -( py - cy ) / k;
	float wx = me.x + fwd * fx + right * rx;
	float wy = me.y + fwd * fy + right * ry;
	const float W = 8192.0f / g_radarMap.zoom;
	const float H = W * 0.75f;

	if( g_radarMap.rotated )
	{
		*u = ( wx - ( g_radarMap.ox - W * 0.5f )) / W;
		*v = (( g_radarMap.oy + H * 0.5f ) - wy ) / H;
	}
	else
	{
		*u = (( g_radarMap.oy + W * 0.5f ) - wy ) / W;
		*v = (( g_radarMap.ox + H * 0.5f ) - wx ) / H;
	}
}

'''
need("void CHudRadar::DrawCircular( float flTime )\n{")
s = s.replace("void CHudRadar::DrawCircular( float flTime )\n{", HELP.lstrip("\n") + "void CHudRadar::DrawCircular( float flTime )\n{", 1)

OLD = '''	// background disc and ring
	for( int i = 0; i < N; i++ )
	{
		float a0 = 2.0f * M_PI * i / N, a1 = 2.0f * M_PI * ( i + 1 ) / N;
		float c0 = cos( a0 ), s0 = sin( a0 ), c1 = cos( a1 ), s1 = sin( a1 );
		float ro = R + 2.0f * s;

		Radar_Tri( cx, cy, cx + c0 * R, cy + s0 * R, cx + c1 * R, cy + s1 * R, 0, 0, 0, 150 );
'''
NEW = '''	// background disc: the map picture when there is one
	Radar_LoadMap();
	const bool useMap = g_radarMap.ok;
	const float mk = R / range;

	// black disc: the radar stays black wherever the map picture ends
	for( int i = 0; i < N; i++ )
	{
		float a0 = 2.0f * M_PI * i / N, a1 = 2.0f * M_PI * ( i + 1 ) / N;

		Radar_Tri( cx, cy, cx + cos( a0 ) * R, cy + sin( a0 ) * R, cx + cos( a1 ) * R, cy + sin( a1 ) * R, 0, 0, 0, useMap ? 235 : 150 );
	}

	if( useMap )
	{
		gRenderAPI.GL_Bind( 0, g_radarMap.tex );

		for( int i = 0; i < N; i++ )
		{
			float a0 = 2.0f * M_PI * i / N, a1 = 2.0f * M_PI * ( i + 1 ) / N;
			float x1 = cx + cos( a0 ) * R, y1 = cy + sin( a0 ) * R;
			float x2 = cx + cos( a1 ) * R, y2 = cy + sin( a1 ) * R;
			float u0, v0, u1, v1, u2, v2;

			Radar_MapUV( cx, cy, cx, cy, mk, me, fx, fy, rx, ry, &u0, &v0 );
			Radar_MapUV( x1, y1, cx, cy, mk, me, fx, fy, rx, ry, &u1, &v1 );
			Radar_MapUV( x2, y2, cx, cy, mk, me, fx, fy, rx, ry, &u2, &v2 );
			Radar_TriUVClip( cx, cy, u0, v0, x1, y1, u1, v1, x2, y2, u2, v2, 235 );
		}
	}

	gRenderAPI.GL_Bind( 0, gHUD.m_WhiteTex );

	// ring
	for( int i = 0; i < N; i++ )
	{
		float a0 = 2.0f * M_PI * i / N, a1 = 2.0f * M_PI * ( i + 1 ) / N;
		float c0 = cos( a0 ), s0 = sin( a0 ), c1 = cos( a1 ), s1 = sin( a1 );
		float ro = R + 2.0f * s;

'''
need(OLD)
s = s.replace(OLD, NEW, 1)
open(p, "w", newline="").write(s.replace("\n", nl))
print("radar map ok")
PY
