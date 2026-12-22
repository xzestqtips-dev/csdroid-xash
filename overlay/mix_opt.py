# Faster resampling in the sound mixer: 32.32 fixed point instead of per-sample doubles
import re
p = "xash3d-fwgs/engine/client/sound/s_mix.c"
s = open(p).read()
if "CSD_FP" not in s:
    def body(name, stereo, lerp):
        st = "( pos >> 32 ) * 2" if stereo else "pos >> 32"
        out = "#define %s( x ) \\\n" % name
        L = ["static void S_Mix%s ## x( portable_samplepair_t *pbuf, const int *volume, const void *buf, double offset_frac, double rate_scale, int num_samples )" % name[len("S_MakeMix"):],
             "{",
             "\tconst int##x##_t *data = buf;",
             "\tuint64_t pos = (uint64_t)( offset_frac * CSD_FP );",
             "\tconst uint64_t step = (uint64_t)( rate_scale * CSD_FP );",
             "\tconst int lv = volume[0], rv = volume[1];",
             "\tfor( int i = 0; i < num_samples; i++, pos += step )",
             "\t{",
             "\t\tconst size_t idx = %s;" % st]
        if lerp:
            L.append("\t\tconst int frac = (uint32_t)pos >> 17;")
            def interp(v, a, b):
                return "\t\tconst int %s = data[%s] + ((( data[%s] - data[%s] ) * frac ) >> 15 );" % (v, a, b, a)
            if stereo:
                L += [interp("l", "idx", "idx + 2"), interp("r", "idx + 1", "idx + 3")]
            else:
                L += [interp("l", "idx", "idx + 1"), "\t\tconst int r = l;"]
        else:
            L += ["\t\tconst int l = data[idx];",
                  "\t\tconst int r = data[idx + 1];" if stereo else "\t\tconst int r = l;"]
        L += ["\t\tpbuf[i].left  += ( l * lv ) >> ( x - 8 );",
              "\t\tpbuf[i].right += ( r * rv ) >> ( x - 8 );",
              "\t}",
              "}"]
        return out + "".join("\t%s \\\n" % x for x in L) + "\n"

    a = s.index("#define S_MakeMixMonoPitch( x )")
    b = s.index("S_MakeMixMono( 8 )\n")
    new = "#define CSD_FP 4294967296.0\n\n" + "".join(
        body(n, st, lp) for n, st, lp in (("S_MakeMixMonoPitch", False, False), ("S_MakeMixStereoPitch", True, False),
                                          ("S_MakeMixMonoLerp", False, True), ("S_MakeMixStereoLerp", True, True)))
    open(p, "w").write(s[:a] + new + s[b:])
print("mixer optimized")
