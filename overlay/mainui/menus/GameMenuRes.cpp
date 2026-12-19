/*
GameMenuRes.cpp - build the main menu from resource/GameMenu.res

Reads the GoldSrc/GameUI KeyValues file shipped with Counter-Strike 1.6,
so the entries, their order and their labels are the original ones.
If the file is missing, nothing here is active and the stock menu is used.
*/

#include <string>
#include <vector>
#include <ctype.h>
#include <string.h>

#include "Framework.h"
#include "PicButton.h"
#include "Utils.h"
#include "BaseMenu.h"

// hooks called from Main.cpp (see patch_mainui.py)
void CSRes_Init( CMenuFramework *fw );
bool CSRes_Active( void );
int  CSRes_Layout( int x, int bottomY, bool connected, int maxClients );

typedef std::vector< std::pair<std::string, std::string> > KVList;

struct ResEntry
{
	std::string label;
	std::string command;
	bool onlyInGame;
	bool onlyInMenu;
	bool notSingle;
	bool notMulti;
};

class CMenuResButton : public CMenuPicButton
{
public:
	ResEntry e;
	std::string text; // owns the displayed string
};

static std::vector<CMenuResButton*> g_buttons;

static std::string Lower( std::string s )
{
	for( size_t i = 0; i < s.size(); i++ )
		s[i] = (char)tolower( (unsigned char)s[i] );
	return s;
}

// ---- tiny KeyValues tokenizer -------------------------------------------

struct Tok { int type; std::string s; }; // 0 string, 1 '{', 2 '}'

static std::vector<Tok> Tokenize( const char *p )
{
	std::vector<Tok> out;

	while( *p )
	{
		if( isspace( (unsigned char)*p )) { p++; continue; }

		if( p[0] == '/' && p[1] == '/' )
		{
			while( *p && *p != '\n' ) p++;
			continue;
		}

		if( *p == '{' ) { out.push_back( Tok{ 1, "" } ); p++; continue; }
		if( *p == '}' ) { out.push_back( Tok{ 2, "" } ); p++; continue; }

		std::string s;

		if( *p == '"' )
		{
			p++;
			while( *p && *p != '"' ) s += *p++;
			if( *p ) p++;
		}
		else
		{
			while( *p && !isspace( (unsigned char)*p ) && *p != '{' && *p != '}' ) s += *p++;
		}

		out.push_back( Tok{ 0, s } );
	}

	return out;
}

// parse one { ... } body of simple key/value pairs, ignoring nested blocks
static void ParseBlock( const std::vector<Tok> &t, size_t &i, KVList &kv )
{
	// t[i] is '{'
	i++;
	while( i < t.size() && t[i].type != 2 )
	{
		if( t[i].type == 0 )
		{
			std::string key = t[i].s;
			i++;

			if( i < t.size() && t[i].type == 0 )
			{
				kv.push_back( std::make_pair( key, t[i].s ));
				i++;
			}
			else if( i < t.size() && t[i].type == 1 )
			{
				KVList ignored;
				ParseBlock( t, i, ignored );
			}
		}
		else if( t[i].type == 1 )
		{
			KVList ignored;
			ParseBlock( t, i, ignored );
		}
		else i++;
	}
	if( i < t.size() ) i++; // '}'
}

static std::string Get( const KVList &kv, const char *key )
{
	std::string k = Lower( key );
	for( size_t i = 0; i < kv.size(); i++ )
		if( Lower( kv[i].first ) == k ) return kv[i].second;
	return "";
}

static bool ParseGameMenu( const char *data, std::vector<ResEntry> &out )
{
	std::vector<Tok> t = Tokenize( data );

	size_t i = 0;
	if( t.size() < 3 || t[0].type != 0 || t[1].type != 1 )
		return false;

	i = 1; // at '{' of GameMenu
	i++;

	while( i < t.size() && t[i].type != 2 )
	{
		if( t[i].type == 0 && i + 1 < t.size() && t[i + 1].type == 1 )
		{
			i++;
			KVList kv;
			ParseBlock( t, i, kv );

			ResEntry e;
			e.label = Get( kv, "label" );
			e.command = Get( kv, "command" );
			e.onlyInGame = Get( kv, "OnlyInGame" ) == "1";
			e.onlyInMenu = Get( kv, "OnlyInMenu" ) == "1";
			e.notSingle = Get( kv, "notsingle" ) == "1";
			e.notMulti = Get( kv, "notmulti" ) == "1";

			if( !e.command.empty() )
				out.push_back( e );
		}
		else i++;
	}

	return !out.empty();
}

// ---- command mapping ----------------------------------------------------

static void RunCommand( const std::string &cmd )
{
	if( cmd == "ResumeGame" ) UI_CloseMenu();
	else if( cmd == "Disconnect" ) EngFuncs::ClientCmd( false, "disconnect\n" );
	else if( cmd == "OpenNewGameDialog" ) UI_NewGame_Menu();
	else if( cmd == "OpenLoadGameDialog" ) UI_LoadGame_Menu();
	else if( cmd == "OpenSaveGameDialog" ) UI_SaveGame_Menu();
	else if( cmd == "OpenServerBrowser" ) UI_ServerBrowser_Menu();
	else if( cmd == "OpenCreateMultiplayerGameDialog" ) UI_CreateGame_Menu();
	else if( cmd == "OpenOptionsDialog" ) UI_Options_Menu();
	else if( cmd == "Quit" || cmd == "QuitNoConfirm" ) EngFuncs::ClientCmd( false, "menu_quit\n" );
	else if( cmd.compare( 0, 7, "engine " ) == 0 )
		EngFuncs::ClientCmdF( false, "%s\n", cmd.c_str() + 7 );
}

static bool Supported( const std::string &cmd )
{
	static const char *known[] = {
		"ResumeGame", "Disconnect", "OpenNewGameDialog", "OpenLoadGameDialog",
		"OpenSaveGameDialog", "OpenServerBrowser", "OpenCreateMultiplayerGameDialog",
		"OpenOptionsDialog", "Quit", "QuitNoConfirm", 0
	};

	for( int i = 0; known[i]; i++ )
		if( cmd == known[i] ) return true;

	return cmd.compare( 0, 7, "engine " ) == 0;
}

static void ButtonCb( CMenuBaseItem *pSelf, void * )
{
	RunCommand( static_cast<CMenuResButton*>( pSelf )->e.command );
}

static std::string MakeLabel( const std::string &raw )
{
	std::string key = raw;

	if( !key.empty() && key[0] == '#' )
		key = L( key.c_str() + 1 );

	std::string out;
	for( size_t i = 0; i < key.size(); i++ )
	{
		if( key[i] == '&' ) continue; // keyboard accelerator marker
		out += (char)toupper( (unsigned char)key[i] );
	}
	return out;
}

// ---- public hooks -------------------------------------------------------

void CSRes_Init( CMenuFramework *fw )
{
	if( !g_buttons.empty() )
		return;

	int len = 0;
	char *data = (char*)EngFuncs::COM_LoadFile( "resource/GameMenu.res", &len );

	if( !data )
		return;

	std::vector<ResEntry> entries;
	bool ok = ParseGameMenu( data, entries );
	EngFuncs::COM_FreeFile( data );

	if( !ok )
		return;

	for( size_t i = 0; i < entries.size(); i++ )
	{
		if( !Supported( entries[i].command ))
			continue;

		CMenuResButton *b = new CMenuResButton;
		b->e = entries[i];
		b->text = MakeLabel( entries[i].label );
		b->SetNameAndStatus( b->text.c_str(), "" );
		b->iFlags |= QMF_NOTIFY;
		b->onReleased = CEventCallback( ButtonCb );
		b->SetVisibility( false );
		fw->AddItem( *b );
		g_buttons.push_back( b );
	}
}

bool CSRes_Active( void )
{
	return !g_buttons.empty();
}

// places visible entries bottom-aligned above bottomY, returns the next free y
int CSRes_Layout( int x, int bottomY, bool connected, int maxClients )
{
	const int gap = 49;
	const bool single = connected && maxClients < 2;
	const bool multi = connected && maxClients >= 2;

	std::vector<CMenuResButton*> shown;

	for( size_t i = 0; i < g_buttons.size(); i++ )
	{
		const ResEntry &e = g_buttons[i]->e;
		bool vis = true;

		if( e.onlyInGame && !connected ) vis = false;
		if( e.onlyInMenu && connected ) vis = false;
		if( e.notSingle && single ) vis = false;
		if( e.notMulti && multi ) vis = false;

		g_buttons[i]->SetVisibility( vis );
		if( vis ) shown.push_back( g_buttons[i] );
	}

	int y = bottomY - (int)shown.size() * gap;

	for( size_t i = 0; i < shown.size(); i++, y += gap )
		shown[i]->SetCoord( x, y );

	return y; // console goes below the list
}
