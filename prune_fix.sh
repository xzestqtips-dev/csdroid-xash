set -e
python3 - <<'PY'
p="overlay/java/AssetLoaderActivity.java"
s=open(p).read()
assert "private static void prune(" not in s
old="for (String r : ROOTS) syncDir(new File(media, r), new File(base, r), fresh);"
new="""for (String r : ROOTS) {
				File ms = new File(media, r);
				if (ms.isDirectory() && ms.listFiles() != null) prune(ms, new File(base, r));
				syncDir(ms, new File(base, r), fresh);
			}"""
assert old in s
s=s.replace(old,new,1)
helper="""
	private static final Set<String> PRUNE = new HashSet<>(Arrays.asList(
		"wad", "bsp", "mdl", "spr", "wav", "mp3", "tga", "bmp", "png", "res"));

	/** Delete imported files from the private game dir once they are removed from the media folder. */
	private static void prune(File src, File dst) {
		File[] mine = dst.listFiles();
		if (mine == null) return;
		for (File d : mine) {
			String n = d.getName();
			if (n.startsWith(".") || n.equals("screenshots") || KEEP.contains(n)) continue;
			File s = new File(src, n);
			if (d.isDirectory()) { prune(s, d); continue; }
			if (s.exists()) continue;
			if (d.lastModified() <= 2000) continue; // bundled asset
			int dot = n.lastIndexOf(".");
			if (dot < 0 || !PRUNE.contains(n.substring(dot + 1).toLowerCase())) continue;
			d.delete();
		}
	}
"""
a="\t/** Copy new/changed files from the media folder"
assert a in s
s=s.replace(a,helper+"\n"+a,1)
open(p,"w").write(s)
PY
grep -c "prune(" overlay/java/AssetLoaderActivity.java
git add -A && git commit -qm "loader: prune deleted custom files" && git push
