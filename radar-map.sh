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
// overview .bmp (8/24/32 bit, uncompressed) -> RGBA. Overviews use pure green as "no map", it becomes black.
static int Radar_RdI( const byte *p ) { int v; memcpy( &v, p, 4 ); return v; }
static int Radar_RdS( const byte *p ) { short v; memcpy( &v, p, 2 ); return v; }

static byte *Radar_DecodeBMP( const byte *d, int len, int *outw, int *outh )
{
	if( len < 54 || d[0] != 'B' || d[1] != 'M' )
		return NULL;

	const int dataOff = Radar_RdI( d + 10 );
	const int hdr = Radar_RdI( d + 14 );
	const int width = Radar_RdI( d + 18 );
	int height = Radar_RdI( d + 22 );
	const int bpp = Radar_RdS( d + 28 );
	const int comp = Radar_RdI( d + 30 );
	int colors = Radar_RdI( d + 46 );
	const bool topdown = height < 0;

	if( topdown )
		height = -height;

	if( width < 1 || height < 1 || width > 4096 || height > 4096 || ( comp != 0 && comp != 3 ))
		return NULL;

	if( bpp != 8 && bpp != 24 && bpp != 32 )
		return NULL;

	const int stride = (( width * bpp + 31 ) / 32 ) * 4;
	if( dataOff < 54 || (long long)dataOff + (long long)stride * height > len )
		return NULL;

	const byte *pal = d + 14 + hdr;
	if( bpp == 8 )
	{
		if( colors <= 0 || colors > 256 )
			colors = 256;
		if( 14 + hdr + colors * 4 > len )
			return NULL;
	}

	byte *out = (byte *)malloc( (size_t)width * height * 4 );
	if( !out )
		return NULL;

	for( int y = 0; y < height; y++ )
	{
		const byte *row = d + dataOff + stride * ( topdown ? y : height - 1 - y );
		byte *dst = out + (size_t)y * width * 4;

		for( int x = 0; x < width; x++ )
		{
			int r, g, b;

			if( bpp == 8 )
			{
				int i = row[x];
				if( i >= colors ) i = 0;
				b = pal[i * 4]; g = pal[i * 4 + 1]; r = pal[i * 4 + 2];
			}
			else
			{
				const byte *px = row + x * ( bpp / 8 );
				b = px[0]; g = px[1]; r = px[2];
			}

			if( g > 200 && r < 90 && b < 90 )
				r = g = b = 0;

			dst[x * 4] = r; dst[x * 4 + 1] = g; dst[x * 4 + 2] = b; dst[x * 4 + 3] = 255;
		}
	}

	*outw = width;
	*outh = height;
	return out;
}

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

	int ilen = 0, iw = 0, ih = 0;
	byte *img = (byte *)gEngfuncs.COM_LoadFile( image, 5, &ilen );
	byte *rgba = img ? Radar_DecodeBMP( img, ilen, &iw, &ih ) : NULL;

	if( img )
		gEngfuncs.COM_FreeFile( img );

	if( rgba )
	{
		char tname[96];
		V_snprintf( tname, sizeof( tname ), "*radar_%s", base );
		g_radarMap.tex = gRenderAPI.GL_CreateTexture( tname, iw, ih, rgba, (texFlags_t)( TF_NOMIPMAP | TF_CLAMP | TF_HAS_ALPHA ));
		free( rgba );
	}
	else if( img )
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

struct RadarV { float x, y, u, v; };

static float Radar_PlaneDist( const RadarV &p, int plane )
{
	switch( plane )
	{
	case 0: return p.u;
	case 1: return 1.0f - p.u;
	case 2: return p.v;
	default: return 1.0f - p.v;
	}
}

static int Radar_ClipEdge( const RadarV *in, int n, RadarV *out, int plane )
{
	int m = 0;

	for( int i = 0; i < n; i++ )
	{
		const RadarV &a = in[i], &b = in[( i + 1 ) % n];
		float da = Radar_PlaneDist( a, plane ), db = Radar_PlaneDist( b, plane );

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

// draw a triangle of the picture, cut to the part of the picture that really exists
static void Radar_MapTri( const RadarV &a, const RadarV &b, const RadarV &c, int alpha )
{
	RadarV buf1[16], buf2[16];
	int n = 3;

	buf1[0] = a; buf1[1] = b; buf1[2] = c;

	n = Radar_ClipEdge( buf1, n, buf2, 0 ); if( n < 3 ) return;
	n = Radar_ClipEdge( buf2, n, buf1, 1 ); if( n < 3 ) return;
	n = Radar_ClipEdge( buf1, n, buf2, 2 ); if( n < 3 ) return;
	n = Radar_ClipEdge( buf2, n, buf1, 3 ); if( n < 3 ) return;

	for( int i = 1; i < n - 1; i++ )
		Radar_TriUV( buf1[0].x, buf1[0].y, buf1[0].u, buf1[0].v, buf1[i].x, buf1[i].y, buf1[i].u, buf1[i].v,
			buf1[i + 1].x, buf1[i + 1].y, buf1[i + 1].u, buf1[i + 1].v, alpha );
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

	// black disc under everything
	for( int i = 0; i < N; i++ )
	{
		float a0 = 2.0f * M_PI * i / N, a1 = 2.0f * M_PI * ( i + 1 ) / N;
		Radar_Tri( cx, cy, cx + cos( a0 ) * R, cy + sin( a0 ) * R, cx + cos( a1 ) * R, cy + sin( a1 ) * R, 0, 0, 0, 215 );
	}

	if( useMap )
	{
		gRenderAPI.GL_Bind( 0, g_radarMap.tex );

		for( int i = 0; i < N; i++ )
		{
			float a0 = 2.0f * M_PI * i / N, a1 = 2.0f * M_PI * ( i + 1 ) / N;
			RadarV c, p1, p2;

			c.x = cx; c.y = cy;
			p1.x = cx + cos( a0 ) * R; p1.y = cy + sin( a0 ) * R;
			p2.x = cx + cos( a1 ) * R; p2.y = cy + sin( a1 ) * R;

			Radar_MapUV( c.x, c.y, cx, cy, mk, me, fx, fy, rx, ry, &c.u, &c.v );
			Radar_MapUV( p1.x, p1.y, cx, cy, mk, me, fx, fy, rx, ry, &p1.u, &p1.v );
			Radar_MapUV( p2.x, p2.y, cx, cy, mk, me, fx, fy, rx, ry, &p2.u, &p2.v );
			Radar_MapTri( c, p1, p2, 255 );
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
