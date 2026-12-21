// Steam CS 1.6 "Current Players" window. The client fills csd_pl1..32
// ("0name" or "1name", 1 = muted) when asked with csd_players.
#include "Framework.h"
#include "keydefs.h"
#include "Utils.h"

namespace
{
const int WIN_W = 420, WIN_H = 520, ROW = 30, ROWS = 12, LIST_Y = 78;

class CCsdPlayers : public CMenuBaseWindow
{
public:
	CCsdPlayers() : CMenuBaseWindow( "CCsdPlayers" ) { }

	void Show() override
	{
		CMenuBaseWindow::Show();
		m_sel = 0;
		m_top = 0;
		EngFuncs::ClientCmd( true, "csd_players\n" );
	}

	void Draw() override;
	bool KeyDown( int key ) override;

private:
	void _VidInit() override
	{
		pos.x = uiStatic.xOffset + ( uiStatic.width - WIN_W ) / 2;
		pos.y = uiStatic.yOffset + ( 768 - WIN_H ) / 2;
		size.w = WIN_W;
		size.h = WIN_H;
		CalcPosition();
		CalcSizes();
	}

	int X( int v ) { return m_scPos.x + (int)( v * uiStatic.scaleX ); }
	int Y( int v ) { return m_scPos.y + (int)( v * uiStatic.scaleY ); }
	int W( int v ) { return (int)( v * uiStatic.scaleX ); }
	int H( int v ) { return (int)( v * uiStatic.scaleY ); }
	bool Over( int x, int y, int w, int h ) { return UI_CursorInRect( X( x ), Y( y ), W( w ), H( h )); }
	void Text( int x, int y, int w, const char *s, unsigned int col )
	{
		UI_DrawString( uiStatic.hDefaultFont, X( x ), Y( y ), W( w ), H( ROW ), s, col, H( 18 ),
			QM_LEFT, ETF_NOSIZELIMIT | ETF_FORCECOL );
	}
	void Button( int x, int y, int w, const char *s )
	{
		UI_DrawSteamBevel( X( x ), Y( y ), W( w ), H( 34 ), false, Over( x, y, w, 34 ) ? STEAM_BG_LIGHT : STEAM_BG );
		Text( x + 12, y + 2, w - 12, s, STEAM_TEXT );
	}
	// value of a player slot, "" when empty
	const char *Slot( int i )
	{
		char name[16];
		snprintf( name, sizeof( name ), "csd_pl%i", i );
		return EngFuncs::GetCvarString( name );
	}
	int Players( int *slots )
	{
		int n = 0;
		for( int i = 1; i <= 32; i++ )
		{
			if( Slot( i )[0] )
				slots[n++] = i;
		}
		return n;
	}

	int m_sel, m_top; // m_sel is a slot, 0 = none
};

void CCsdPlayers::Draw()
{
	int slots[32], n = Players( slots );

	UI_DrawSteamWindow( m_scPos.x, m_scPos.y, m_scSize.w, m_scSize.h, "Current Players" );
	Text( 24, 44, 250, "Name", STEAM_TEXT_SEL );
	Text( 300, 44, 100, "Voice", STEAM_TEXT_SEL );
	UI_DrawSteamBevel( X( 20 ), Y( LIST_Y - 4 ), W( WIN_W - 40 ), H( ROW * ROWS + 8 ), true, STEAM_BG_DARK );

	for( int row = 0; row < ROWS && m_top + row < n; row++ )
	{
		int slot = slots[m_top + row], y = LIST_Y + row * ROW;
		const char *v = Slot( slot );

		if( slot == m_sel )
			UI_FillRect( X( 22 ), Y( y ), W( WIN_W - 44 ), H( ROW ), STEAM_BG_LIGHT );
		Text( 28, y, 260, v + 1, STEAM_TEXT );
		if( v[0] == '1' )
			Text( 300, y, 100, "Muted", STEAM_TEXT_DIS );
	}

	if( n > ROWS )
	{
		Button( 20, 456, 44, "Up" );
		Button( 72, 456, 64, "Down" );
	}
	Button( 150, 456, 130, m_sel && Slot( m_sel )[0] == '1' ? "Unmute" : "Mute" );
	Button( 300, 456, 100, "Close" );
}

bool CCsdPlayers::KeyDown( int key )
{
	if( !UI::Key::IsLeftMouse( key ))
		return CMenuBaseWindow::KeyDown( key );

	int slots[32], n = Players( slots );

	if( Over( 300, 456, 100, 34 ))
		Hide();
	else if( Over( 150, 456, 130, 34 ))
	{
		if( m_sel && Slot( m_sel )[0] )
			EngFuncs::ClientCmdF( true, "csd_mute %i\n", m_sel );
	}
	else if( n > ROWS && Over( 20, 456, 44, 34 ))
		m_top = m_top > 0 ? m_top - 1 : 0;
	else if( n > ROWS && Over( 72, 456, 64, 34 ))
		m_top = m_top < n - ROWS ? m_top + 1 : m_top;
	else
	{
		for( int row = 0; row < ROWS && m_top + row < n; row++ )
		{
			if( Over( 20, LIST_Y + row * ROW, WIN_W - 40, ROW ))
				m_sel = slots[m_top + row];
		}
	}
	return true;
}
}

ADD_MENU( menu_csd_players, CCsdPlayers, UI_CsdPlayers_Menu );
