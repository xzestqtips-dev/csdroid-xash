# hud_glow 0..1: soft glow around the additive HUD sprites (numbers and icons).
E = "xash3d-fwgs/engine/client/"

def edit(path, old, new):
    s = open(E + path, errors="surrogateescape").read()
    if new in s:
        return
    if s.count(old) != 1:
        raise SystemExit("hud-glow: anchor not found in %s: %r" % (path, old))
    open(E + path, "w", errors="surrogateescape").write(s.replace(old, new, 1))

G = "dll_int/cl_game.c"
edit(G, "static void GAME_EXPORT pfnSPR_DrawAdditive( int frame, int x, int y, const wrect_t *prc )\n{\n",
"""CVAR_DEFINE_AUTO( hud_glow, "0", FCVAR_ARCHIVE, "glow around HUD sprites, 0 to 1" );

// faint copies around the sprite; additive blending has to be set already
static void CSD_DrawGlow( int frame, int x, int y, const wrect_t *prc )
{
	static const int off[8][2] = { {-1,0}, {1,0}, {0,-1}, {0,1}, {-1,-1}, {1,-1}, {-1,1}, {1,1} };
	float amount = bound( 0.0f, hud_glow.value, 1.0f );
	int spread = Q_max( 2, refState.height / 360 );
	byte saved[4];
	int i, ring;

	if( amount <= 0.0f )
		return;

	Vector4Copy( clgame.ds.spriteColor, saved );
	for( ring = 1; ring <= 2; ring++ )
	{
		for( i = 0; i < 3; i++ )
			clgame.ds.spriteColor[i] = saved[i] * amount * ( ring == 1 ? 0.18f : 0.08f );
		for( i = 0; i < 8; i++ )
			SPR_DrawGeneric( frame, x + off[i][0] * spread * ring, y + off[i][1] * spread * ring, -1, -1, prc );
	}
	Vector4Copy( saved, clgame.ds.spriteColor );
}

static void GAME_EXPORT pfnSPR_DrawAdditive( int frame, int x, int y, const wrect_t *prc )
{
""")
edit(G, "\tref.dllFuncs.GL_SetRenderMode( kRenderTransAdd );\n#else\n\tpglEnable( GL_BLEND );\n\tpglBlendFunc( GL_ONE, GL_ONE );\n#endif\n\n\tSPR_DrawGeneric( frame, x, y, -1, -1, prc );",
        "\tref.dllFuncs.GL_SetRenderMode( kRenderTransAdd );\n#else\n\tpglEnable( GL_BLEND );\n\tpglBlendFunc( GL_ONE, GL_ONE );\n#endif\n\n\tCSD_DrawGlow( frame, x, y, prc );\n\tSPR_DrawGeneric( frame, x, y, -1, -1, prc );")
edit("cl_main.c", "\tCvar_RegisterVariable( &dev_overview );\n",
     "\tCvar_RegisterVariable( &dev_overview );\n\t{\n\t\textern convar_t hud_glow;\n\t\tCvar_RegisterVariable( &hud_glow );\n\t}\n")
print("ok hud glow")
