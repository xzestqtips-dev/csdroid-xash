# Engine side of two Steam voice options: mic boost and muting other sounds.
S = "xash3d-fwgs/engine/client/sound/"

p = S + "voice.c"
s = open(p).read()
if "voice_mic_boost" not in s:
    a = "static CVAR_DEFINE_AUTO( voice_scale,"
    assert s.count(a) == 1
    s = s.replace(a, 'static CVAR_DEFINE_AUTO( voice_mic_boost, "0", FCVAR_ARCHIVE, "raise the microphone level" );\n'
                  'CVAR_DEFINE_AUTO( voice_overdrive, "0", FCVAR_ARCHIVE, "how much to mute other sounds during voice chat, 0-1" );\n' + a)
    a = "voice_transmit_scale.value );"
    assert s.count(a) == 2
    s = s.replace(a, "voice_transmit_scale.value * ( voice_mic_boost.value ? 1.41f : 1.0f ));")
    a = "\tCvar_RegisterVariable( &voice_scale );"
    assert s.count(a) == 1
    s = s.replace(a, "\tCvar_RegisterVariable( &voice_mic_boost );\n\tCvar_RegisterVariable( &voice_overdrive );\n" + a)
    open(p, "w").write(s)

p = S + "s_mix.c"
s = open(p).read()
if "voice_overdrive" not in s:
    a = "static void S_MixBufferWithGain("
    assert s.count(a) == 1
    s = s.replace(a, '''extern convar_t voice_overdrive;

static qboolean S_VoicePlaying( void )
{
	for( size_t i = 0; i < snd.max_raw_channels; i++ )
	{
		const rawchan_t *ch = snd.raw_channels[i];

		if( ch && ( ch->leftvol || ch->rightvol ) && ch->s_rawend > snd.paintedtime
			&& ( CL_IsPlayerIndex( ch->entnum ) || ch->entnum == VOICE_LOOPBACK_INDEX ))
			return true;
	}
	return false;
}

''' + a)
    a = "S_MixBufferWithGain( paintbuffer, roombuffer, num_samples, gain );"
    assert s.count(a) == 1
    s = s.replace(a, "S_MixBufferWithGain( paintbuffer, roombuffer, num_samples,\n\t\t\t\tS_VoicePlaying() ? gain * ( 1.0f - bound( 0.0f, voice_overdrive.value, 1.0f )) : gain );")
    open(p, "w").write(s)
