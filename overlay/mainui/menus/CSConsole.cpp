/*
CSConsole.cpp - CS 1.6 style floating console window

The menu module cannot read the engine console buffer, so output is taken
from the engine log (the loader passes -log, the engine writes
$XASH3D_BASEDIR/engine.log and flushes it on every print).
Commands go through ClientCmd. Esc closes the window, the mouse wheel
scrolls, the title bar can be dragged.
*/

#include <string>
#include <vector>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "Framework.h"
#include "BaseWindow.h"
#include "Field.h"
#include "keydefs.h"
#include "BaseMenu.h"
#include "Utils.h"

#define CON_TAIL_BYTES   (24 * 1024)
#define CON_MAX_LINES    300
#define CON_REFRESH_MS   250

class CMenuCSConsole : public CMenuBaseWindow
{
public:
	CMenuCSConsole() : CMenuBaseWindow( "CMenuCSConsole" )
	{
		m_iScroll = 0;
		m_iLastRead = 0;
		m_iHistoryPos = 0;
	}

	void Show() override;
	void Hide() override;
	void Draw() override;
	bool KeyDown( int key ) override;

private:
	void _Init() override;
	void _VidInit() override;

	void Refresh();
	void Submit();
	static std::string LogPath();

	CMenuField input;
	std::vector<std::string> m_lines;
	std::vector<std::string> m_history;
	int m_iScroll;
	int m_iLastRead;
	int m_iHistoryPos;
};

std::string CMenuCSConsole::LogPath()
{
	const char *base = getenv( "XASH3D_BASEDIR" );
	std::string p;

	if( base && base[0] )
	{
		p = base;
		p += "/";
	}
	p += "engine.log";
	return p;
}

// drop ^N colour codes and control characters
static std::string CleanLine( const std::string &in )
{
	std::string out;

	for( size_t i = 0; i < in.size(); i++ )
	{
		unsigned char c = in[i];

		if( c == '^' && i + 1 < in.size() && in[i + 1] >= '0' && in[i + 1] <= '9' )
		{
			i++;
			continue;
		}

		if( c == '\r' )
			continue;

		if( c == '\t' )
			out += "    ";
		else if( c >= 32 || c >= 128 )
			out += (char)c;
	}

	return out;
}

void CMenuCSConsole::Refresh()
{
	if( uiStatic.realTime - m_iLastRead < CON_REFRESH_MS && !m_lines.empty() )
		return;

	m_iLastRead = uiStatic.realTime;

	FILE *f = fopen( LogPath().c_str(), "rb" );

	if( !f )
		f = fopen( "engine.log", "rb" );

	if( !f )
	{
		if( m_lines.empty() )
			m_lines.push_back( "engine.log not found (start the game with -log)" );
		return;
	}

	fseek( f, 0, SEEK_END );
	long len = ftell( f );
	long start = len > CON_TAIL_BYTES ? len - CON_TAIL_BYTES : 0;
	fseek( f, start, SEEK_SET );

	std::string data;
	data.resize( (size_t)( len - start ));

	size_t got = data.empty() ? 0 : fread( &data[0], 1, data.size(), f );
	fclose( f );
	data.resize( got );

	m_lines.clear();

	size_t pos = 0;

	// first line may be cut in half
	if( start > 0 )
	{
		size_t nl = data.find( '\n' );
		pos = nl == std::string::npos ? data.size() : nl + 1;
	}

	while( pos < data.size() )
	{
		size_t nl = data.find( '\n', pos );

		if( nl == std::string::npos )
			nl = data.size();

		m_lines.push_back( CleanLine( data.substr( pos, nl - pos )));
		pos = nl + 1;
	}

	if( m_lines.size() > CON_MAX_LINES )
		m_lines.erase( m_lines.begin(), m_lines.end() - CON_MAX_LINES );
}

void CMenuCSConsole::Submit()
{
	const char *cmd = input.GetBuffer();

	if( !cmd[0] )
		return;

	if( m_history.empty() || m_history.back() != cmd )
		m_history.push_back( cmd );

	m_iHistoryPos = (int)m_history.size();

	// echo like the real console does
	Con_Printf( "]%s\n", cmd );
	EngFuncs::ClientCmdF( false, "%s\n", cmd );

	input.SetBuffer( "" );
	m_iScroll = 0;
	m_iLastRead = 0; // refresh immediately
}

void CMenuCSConsole::Show()
{
	m_iLastRead = 0;
	m_iScroll = 0;
	CMenuBaseWindow::Show();
	SetCursorToItem( input );
}

void CMenuCSConsole::Hide()
{
	// closing a window does not send QM_LOSTFOCUS to its field, so the
	// system keyboard / text mode would stay on and hide the touch buttons
	UI_EnableTextInput( false );
	CMenuBaseWindow::Hide();
}

void CMenuCSConsole::_Init()
{
	bAllowDrag = true;
	iFlags |= QMF_DIALOG;
	input.iMaxLength = 200;
	input.eTextAlignment = QM_LEFT;
	AddItem( input );
}

void CMenuCSConsole::_VidInit()
{
	SetRect( 60, 70, 900, 560 );
	pos.x += uiStatic.xOffset;
	pos.y += uiStatic.yOffset;

	// 28 unit title bar on top, field at the bottom
	input.SetRect( 10, 560 - 44, 900 - 20, 34 );
}

bool CMenuCSConsole::KeyDown( int key )
{
	if( key == K_MWHEELUP || key == K_PGUP )
	{
		m_iScroll += ( key == K_PGUP ) ? 10 : 3;
		return true;
	}

	if( key == K_MWHEELDOWN || key == K_PGDN )
	{
		m_iScroll -= ( key == K_PGDN ) ? 10 : 3;
		if( m_iScroll < 0 )
			m_iScroll = 0;
		return true;
	}

	if( key == K_UPARROW || key == K_DOWNARROW )
	{
		if( m_history.empty() )
			return true;

		m_iHistoryPos += ( key == K_UPARROW ) ? -1 : 1;

		if( m_iHistoryPos < 0 )
			m_iHistoryPos = 0;

		if( m_iHistoryPos >= (int)m_history.size( ))
		{
			m_iHistoryPos = (int)m_history.size();
			input.SetBuffer( "" );
		}
		else
		{
			input.SetBuffer( m_history[m_iHistoryPos].c_str() );
		}
		return true;
	}

	// Enter in the field runs the command; gamepad A opens the on-screen keyboard instead
	if( UI::Key::IsEnter( key ) && key != K_A_BUTTON && ItemAtCursor() == &input )
	{
		Submit();
		return true;
	}

	const bool handled = CMenuBaseWindow::KeyDown( key );

	// tapping the field must always bring up the keyboard
	if( UI::Key::IsLeftMouse( key ) && ItemAtCursor() == &input )
	{
		const Point p = input.GetRenderPosition();
		const Size sz = input.GetRenderSize();

		EngFuncs::SetTextInputRect( p.x, p.y, sz.w, sz.h );
		UI_EnableTextInput( true );
	}

	return handled;
}

void CMenuCSConsole::Draw()
{
	Refresh();

	const int titleH = (int)( 28 * uiStatic.scaleY );
	const int pad = (int)( 8 * uiStatic.scaleX );

	// window: dark translucent body, olive CS 1.6 frame and title bar
	EngFuncs::FillRGBA( m_scPos.x, m_scPos.y, m_scSize.w, m_scSize.h, 40, 44, 32, 235 );
	EngFuncs::FillRGBA( m_scPos.x, m_scPos.y, m_scSize.w, titleH, 76, 88, 68, 255 );
	UI_DrawRectangle( m_scPos, m_scSize, 0xFF889880 );

	UI_DrawString( uiStatic.hDefaultFont,
		m_scPos.x + pad, m_scPos.y, m_scSize.w - pad * 2, titleH,
		"Console", 0xFFFFFFFF, (int)( 20 * uiStatic.scaleY ), QM_LEFT, ETF_NOSIZELIMIT | ETF_FORCECOL );

	// text area
	const int areaX = m_scPos.x + pad;
	const int areaY = m_scPos.y + titleH + pad;
	const int areaW = m_scSize.w - pad * 2;
	const int areaH = m_scSize.h - titleH - (int)( 44 * uiStatic.scaleY ) - pad * 2;

	EngFuncs::FillRGBA( areaX, areaY, areaW, areaH, 0, 0, 0, 150 );

	int lineH = EngFuncs::ConsoleCharacterHeight();
	if( lineH < 8 )
		lineH = 8;

	int digitsW = 0, h = 0;
	EngFuncs::ConsoleStringLen( "MMMMMMMMMM", &digitsW, &h );
	const int charW = digitsW > 0 ? digitsW / 10 : 8;
	const int maxChars = ( areaW - pad * 2 ) / charW;

	const int rows = areaH / lineH;
	const int total = (int)m_lines.size();

	int maxScroll = total > rows ? total - rows : 0;
	if( m_iScroll > maxScroll )
		m_iScroll = maxScroll;

	int last = total - m_iScroll;      // exclusive
	int first = last - rows;
	if( first < 0 )
		first = 0;

	int y = areaY + areaH - ( last - first ) * lineH;

	for( int i = first; i < last; i++, y += lineH )
	{
		std::string line = m_lines[i];

		if( (int)line.size() > maxChars && maxChars > 3 )
			line.resize( maxChars );

		const bool cmd = !line.empty() && line[0] == ']';

		EngFuncs::DrawSetTextColor( cmd ? 255 : 230, cmd ? 220 : 230, cmd ? 120 : 200 );
		EngFuncs::DrawConsoleString( areaX + pad, y, line.c_str() );
	}

	if( m_iScroll > 0 )
	{
		EngFuncs::DrawSetTextColor( 255, 200, 40 );
		EngFuncs::DrawConsoleString( areaX + areaW - charW * 12, areaY + 2, "-- scrolled --" );
	}

	// input field and children
	CMenuBaseWindow::Draw();
}

ADD_MENU( menu_cs_console, CMenuCSConsole, UI_CSConsole_Menu );
