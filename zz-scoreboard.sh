#!/bin/bash
# Scoreboard drawn at the positions of the Steam CS 1.6 one.
# All numbers are pixels on a 640x480 screen, measured from a screenshot; they scale with screen height.
python3 - <<'PY'
C = "cs16-client/cl_dll/"
def rd(p): return open(C + p, errors="surrogateescape").read()
def wr(p, s): open(C + p, "w", errors="surrogateescape").write(s)

s = rd("hud.cpp")
s = s.replace('"scoreboard_showhealth", "1"', '"scoreboard_showhealth", "0"')
wr("hud.cpp", s)

s = rd("hud/scoreboard.cpp")
if "CSD_Draw16" not in s:
    CODE = r'''	if( !m_bForceDraw && gHUD.m_Teamplay ) /* CS-Droid: CSD_Draw16 */
	{
		const float k = ScreenHeight / 480.0f;
		const float ox = ( ScreenWidth - 640.0f * k ) * 0.5f;
#define PX( v ) ((int)( ox + (v) * k + 0.5f ))
#define PY( v ) ((int)( (v) * k + 0.5f ))
		const int half = gHUD.GetCharHeight() / 2;
#define TOP( c ) ( PY( c ) - half )
		const int line = max( 1, (int)( k + 0.5f ));
		char buf[96];

		// panel with stair-stepped corners, in 640x480 pixels like CS 1.6
		static const int step[6] = { 6, 4, 3, 2, 1, 1 };
#define BOX( l, t, rt, bt, cr, cg, cb, ca ) FillRGBABlend( PX( l ), PY( t ), PX( rt ) - PX( l ), PY( bt ) - PY( t ), cr, cg, cb, ca )
#define BG( l, t, rt, bt ) BOX( l, t, rt, bt, 0, 0, 0, 140 )
#define EDGE( l, t, rt, bt ) BOX( l, t, rt, bt, 150, 125, 80, 130 )
		for( int i = 0; i < 6; i++ )
		{
			const int in = step[i], run = i ? max( 1, step[i - 1] - step[i] ) : 520 - in * 2;
			const int rows[2] = { 30 + i, 449 - i };
			for( int j = 0; j < 2; j++ )
			{
				const int yy = rows[j];
				BG( 60 + in, yy, 580 - in, yy + 1 );
				EDGE( 60 + in, yy, 60 + in + run, yy + 1 );
				if( i )
					EDGE( 580 - in - run, yy, 580 - in, yy + 1 );
			}
		}
		BG( 60, 36, 580, 444 );
		EDGE( 60, 36, 61, 444 );
		EDGE( 579, 36, 580, 444 );
#undef BOX
#undef BG
#undef EDGE

		// header
		DrawUtils::DrawHudString( PX( 66 ), TOP( 38 ), PX( 420 ), gHUD.m_szServerName[0] ? gHUD.m_szServerName : "Counter-Strike", 232, 185, 60 );
		if( gHUD.m_pShowMoney->value )
			DrawUtils::DrawHudStringReverse( PX( 445 ), TOP( 44 ), PX( 390 ), Localize( "#Cstrike_ACCOUNT" ), 232, 185, 60 );
		DrawUtils::DrawHudStringReverse( PX( 490 ), TOP( 44 ), PX( 448 ), Localize( "#PlayerScore" ), 232, 185, 60 );
		DrawUtils::DrawHudStringReverse( PX( 536 ), TOP( 44 ), PX( 492 ), Localize( "#PlayerDeath" ), 232, 185, 60 );
		DrawUtils::DrawHudString( PX( 541 ), TOP( 44 ), PX( 578 ), "Latency", 232, 185, 60 );
		FillRGBABlend( PX( 66 ), PY( 52 ), PX( 574 ) - PX( 66 ), line, 232, 185, 60, 70 );

		bool done[MAX_PLAYERS + 1] = { false };
		float y = 70.5f; // centre of the current row

		// 0 = terrorists, 1 = counter-terrorists, 2 = everyone else
		for( int side = 0; side < 3; side++ )
		{
			int list[MAX_PLAYERS], n = 0, frags = 0, r = 255, g = 255, b = 255, num = 0;

			for( int i = 1; i <= MAX_PLAYERS; i++ )
			{
				if( !g_PlayerInfoList[i].name || !g_PlayerInfoList[i].name[0] || done[i] )
					continue;
				const int t = g_PlayerExtraInfo[i].teamnumber;
				if( side == 0 ? t != TEAM_TERRORIST : side == 1 ? t != TEAM_CT : false )
					continue;
				done[i] = true;
				frags += g_PlayerExtraInfo[i].frags;

				// sorted by score, then fewest deaths
				int at = n++;
				while( at > 0 && ( g_PlayerExtraInfo[list[at - 1]].frags < g_PlayerExtraInfo[i].frags
					|| ( g_PlayerExtraInfo[list[at - 1]].frags == g_PlayerExtraInfo[i].frags
						&& g_PlayerExtraInfo[list[at - 1]].deaths > g_PlayerExtraInfo[i].deaths )))
				{
					list[at] = list[at - 1];
					at--;
				}
				list[at] = i;
			}
			if( side == 2 && !n )
				break;
			if( y > 440 )
				break;

			if( side < 2 )
			{
				num = side == 0 ? TEAM_TERRORIST : TEAM_CT;
				if( side == 0 ) { r = 225; g = 75; b = 85; } else { r = 185; g = 212; b = 245; }
				for( int j = 1; j <= m_iNumTeams; j++ )
					if( g_TeamInfo[j].teamnumber == num && g_TeamInfo[j].scores_overriden )
						frags = g_TeamInfo[j].frags;
				const int dash = side == 0 ? 182 : 236; // fixed places, as in CS 1.6
				DrawUtils::DrawHudString( PX( 107 ), TOP( y ), PX( dash - 2 ), side == 0 ? "Terrorists" : "Counter-Terrorists", r, g, b );
				DrawUtils::DrawHudString( PX( dash ), TOP( y ), PX( 420 ), "-", r, g, b );
				snprintf( buf, sizeof( buf ), "%d %s", n, n == 1 ? "player" : "players" );
				DrawUtils::DrawHudString( PX( dash + 18 ), TOP( y ), PX( 420 ), buf, r, g, b );
				DrawUtils::DrawHudNumberString( PX( 490 ), TOP( y ), PX( 448 ), frags, r, g, b );
			}
			else
				DrawUtils::DrawHudString( PX( 107 ), TOP( y ), PX( 420 ), "Spectators", r, g, b );

			FillRGBABlend( PX( 66 ), PY( y + 8 ), PX( 574 ) - PX( 66 ), line, r, g, b, 180 );
			y += 20;

			for( int m = 0; m < n && y <= 440; m++, y += 21 )
			{
				const int i = list[m];
				int cr = r, cg = g, cb = b;

				if( g_PlayerInfoList[i].thisplayer )
				{
					FillRGBABlend( PX( 66 ), PY( y - 10.5f ), PX( 574 ) - PX( 66 ), PY( 21 ), 255, 255, 255, 18 );
					// placeholder for the player picture
					FillRGBABlend( PX( 76 ), PY( y - 10 ), PX( 100 ) - PX( 76 ), PY( y + 10 ) - PY( y - 10 ), 0, 0, 0, 200 );
					FillRGBABlend( PX( 85 ), PY( y - 7 ), PX( 91 ) - PX( 85 ), PY( y - 2 ) - PY( y - 7 ), 190, 190, 190, 200 );
					FillRGBABlend( PX( 81 ), PY( y - 1 ), PX( 95 ) - PX( 81 ), PY( y + 9 ) - PY( y - 1 ), 190, 190, 190, 200 );
				}

				DrawUtils::DrawHudString( PX( 107 ), TOP( y ), PX( 325 ), g_PlayerInfoList[i].name, cr, cg, cb );
				if( g_csd_talk_until[i] > gHUD.m_flTime )
					CSD_DrawSpeaker( PX( 64 ), TOP( y ));

				const char *label = g_PlayerExtraInfo[i].dead ? Localize( "#Cstrike_DEAD" )
					: g_PlayerExtraInfo[i].has_c4 ? Localize( "#Cstrike_BOMB" )
					: g_PlayerExtraInfo[i].vip ? Localize( "#Cstrike_VIP" )
					: g_PlayerExtraInfo[i].has_defuse_kit ? Localize( "#Cstrike_DEFUSE_KIT" ) : NULL;
				if( side < 2 && label )
					DrawUtils::DrawHudString( PX( 332 ), TOP( y ), PX( 390 ), label, cr, cg, cb );

				if( side < 2 )
				{
					if( gHUD.m_pShowMoney->value && g_PlayerExtraInfo[i].sb_account >= 0 )
					{
						snprintf( buf, sizeof( buf ), "$%d", g_PlayerExtraInfo[i].sb_account );
						DrawUtils::DrawHudStringReverse( PX( 445 ), TOP( y ), PX( 390 ), buf, cr, cg, cb );
					}
					DrawUtils::DrawHudNumberString( PX( 490 ), TOP( y ), PX( 448 ), g_PlayerExtraInfo[i].frags, cr, cg, cb );
					DrawUtils::DrawHudNumberString( PX( 536 ), TOP( y ), PX( 492 ), g_PlayerExtraInfo[i].deaths, cr, cg, cb );
				}

			}
			y += 7; // gap before the next team
		}
#undef PX
#undef PY
#undef TOP
		return 1;
	}

'''
    a = "\t// just sort the list on the fly\n"
    if s.count(a) != 1:
        raise SystemExit("scoreboard: anchor found %d times" % s.count(a))
    wr("hud/scoreboard.cpp", s.replace(a, CODE + a))
print("ok scoreboard 1.6")
PY
