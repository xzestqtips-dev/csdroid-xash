/*
SchemeRes.cpp - menu colors from resource/ClientScheme.res

Reads the "Colors" block and a few BaseSettings entries and maps them onto the
menu palette. Only values that exist in the file are applied, anything else
keeps the built-in defaults.
*/

#include <string>
#include <vector>
#include <map>
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>

#include "Framework.h"
#include "BaseMenu.h"

void CSRes_ApplyScheme( void );

struct KVNode
{
	std::string key, val;
	std::vector<KVNode> kids;
	bool block;
	KVNode() : block( false ) { }
};

static std::string Lc( std::string s )
{
	for( size_t i = 0; i < s.size(); i++ ) s[i] = (char)tolower( (unsigned char)s[i] );
	return s;
}

static std::string NextTok( const char *&p, bool &brace )
{
	brace = false;

	for( ;; )
	{
		while( *p && isspace( (unsigned char)*p )) p++;

		if( p[0] == '/' && p[1] == '/' )
		{
			while( *p && *p != '\n' ) p++;
			continue;
		}
		break;
	}

	if( !*p ) return "\x01"; // EOF marker
	if( *p == '{' || *p == '}' )
	{
		brace = true;
		return std::string( 1, *p++ );
	}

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
	return s;
}

static void ParseKids( const char *&p, KVNode &parent, int depth )
{
	for( ;; )
	{
		bool b;
		std::string k = NextTok( p, b );

		if( k == "\x01" || ( b && k == "}" )) return;
		if( b ) continue;

		const char *save = p;
		bool b2;
		std::string v = NextTok( p, b2 );

		KVNode n;
		n.key = k;

		if( b2 && v == "{" )
		{
			n.block = true;
			if( depth < 16 ) ParseKids( p, n, depth + 1 );
		}
		else if( v == "\x01" ) return;
		else if( b2 ) { p = save; continue; }
		else n.val = v;

		parent.kids.push_back( n );
	}
}

static const KVNode *Find( const KVNode &n, const char *key )
{
	std::string k = Lc( key );
	for( size_t i = 0; i < n.kids.size(); i++ )
		if( Lc( n.kids[i].key ) == k ) return &n.kids[i];
	return 0;
}

static bool ParseRGBA( const std::string &s, unsigned int &out )
{
	int r, g, b, a = 255;
	int n = sscanf( s.c_str(), "%d %d %d %d", &r, &g, &b, &a );

	if( n < 3 ) return false;
	if( r < 0 || r > 255 || g < 0 || g > 255 || b < 0 || b > 255 ) return false;
	if( a < 0 || a > 255 ) a = 255;

	out = ( (unsigned)a << 24 ) | ( (unsigned)r << 16 ) | ( (unsigned)g << 8 ) | (unsigned)b;
	return true;
}

// 0xAARRGGBB -> the packing the menu uses
static unsigned int Pack( unsigned int argb )
{
	return argb;
}

void CSRes_ApplyScheme( void )
{
	int len = 0;
	char *data = (char*)EngFuncs::COM_LoadFile( "resource/ClientScheme.res", &len );

	if( !data )
		return;

	std::string text( data, len > 0 ? (size_t)len : 0 );
	EngFuncs::COM_FreeFile( data );

	const char *p = text.c_str();
	KVNode root;
	ParseKids( p, root, 0 );

	// file is "Scheme" { Colors { } BaseSettings { } ... }
	const KVNode *scheme = root.kids.empty() ? 0 : &root.kids[0];
	if( !scheme )
		return;

	const KVNode *colors = Find( *scheme, "Colors" );
	const KVNode *base = Find( *scheme, "BaseSettings" );

	std::map<std::string, unsigned int> palette;

	if( colors )
	{
		for( size_t i = 0; i < colors->kids.size(); i++ )
		{
			unsigned int c;
			if( !colors->kids[i].block && ParseRGBA( colors->kids[i].val, c ))
				palette[Lc( colors->kids[i].key )] = c;
		}
	}

	// look a setting up in BaseSettings (value may name a palette color), then in Colors
	struct Lookup
	{
		const KVNode *base;
		std::map<std::string, unsigned int> &pal;

		bool operator()( const char *name, unsigned int &out ) const
		{
			if( base )
			{
				const KVNode *n = Find( *base, name );

				if( n && !n->block )
				{
					if( ParseRGBA( n->val, out )) return true;

					std::map<std::string, unsigned int>::const_iterator it = pal.find( Lc( n->val ));
					if( it != pal.end() ) { out = it->second; return true; }
				}
			}

			std::map<std::string, unsigned int>::const_iterator it = pal.find( Lc( name ));
			if( it != pal.end() ) { out = it->second; return true; }
			return false;
		}
	} get = { base, palette };

	unsigned int c;
	int applied = 0;

	// button / menu text, hovered text, dialog background, frame
	static const char *textKeys[]  = { "Button.TextColor", "BrightControlText", "ControlText", "BaseText", 0 };
	static const char *focusKeys[] = { "Button.ArmedTextColor", "BrightBaseText", "SelectionText", 0 };
	static const char *bgKeys[]    = { "Frame.BgColor", "ControlBG", "Panel.BgColor", 0 };
	static const char *edgeKeys[]  = { "Border.Bright", "BorderBright", "Border.Dark", 0 };

	for( int i = 0; textKeys[i]; i++ )
		if( get( textKeys[i], c )) { uiPromptTextColor = Pack( c | 0xFF000000 ); applied++; break; }

	for( int i = 0; focusKeys[i]; i++ )
		if( get( focusKeys[i], c )) { uiPromptFocusColor = Pack( c | 0xFF000000 ); applied++; break; }

	for( int i = 0; bgKeys[i]; i++ )
		if( get( bgKeys[i], c )) { uiPromptBgColor = Pack( c | 0xFF000000 ); applied++; break; }

	for( int i = 0; edgeKeys[i]; i++ )
		if( get( edgeKeys[i], c )) { uiInputFgColor = Pack( c | 0xFF000000 ); applied++; break; }

	Con_Printf( "CSRes: ClientScheme.res applied %d colors\n", applied );
}
