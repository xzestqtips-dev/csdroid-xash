package su.xash.engine;

import android.app.Activity;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageInfo;
import android.content.res.AssetManager;
import android.graphics.Color;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.InputType;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Launcher activity. On first launch (or after the APK is replaced) copies
 * assets/valve and assets/cstrike into getExternalFilesDir(), then starts
 * XashActivity with the engine base dir pointed there.
 *
 * Add game data with MT Manager: open the APK, put your files in
 * assets/valve/ and assets/cstrike/, save, sign.
 */
public class AssetLoaderActivity extends Activity {
	// Change launch arguments here.
	private static final String ARGS = "-console -log +sv_lan 1 +maxplayers 8 +map de_dust2";
	private static final String[] ROOTS = { "valve", "cstrike" };
	// Never overwritten once they exist (player settings).
	private static final Set<String> KEEP = new HashSet<>(Arrays.asList(
		"config.cfg", "userconfig.cfg", "opengl.cfg", "video.cfg", "listenserver.cfg", "touch.cfg", "autoexec.cfg"));

	private final Handler ui = new Handler(Looper.getMainLooper());
	private TextView status;
	private ProgressBar bar;
	private LinearLayout root;

	@Override
	protected void onCreate(Bundle b) {
		super.onCreate(b);
		LinearLayout l = new LinearLayout(this);
		l.setOrientation(LinearLayout.VERTICAL);
		l.setGravity(Gravity.CENTER);
		l.setPadding(48, 48, 48, 48);
		l.setBackgroundColor(Color.rgb(40, 44, 30));
		root = l;
		status = new TextView(this);
		status.setTextColor(Color.rgb(220, 200, 120));
		status.setTextSize(16);
		status.setGravity(Gravity.CENTER);
		bar = new ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal);
		l.addView(status);
		l.addView(bar, new LinearLayout.LayoutParams(-1, -2));
		setContentView(l);
		new Thread(this::run, "asset-loader").start();
	}

	/** Game runs from private storage: much faster file access than Android/media (FUSE). */
	private File baseDir() {
		File d = new File(getFilesDir(), "game");
		d.mkdirs();
		return d;
	}

	/** Import folder reachable from any file manager; files here are copied into the private game dir. */
	private File mediaDir() {
		try {
			File[] m = getExternalMediaDirs();
			if (m != null && m.length > 0 && m[0] != null && (m[0].isDirectory() || m[0].mkdirs())) return m[0];
		} catch (Throwable ignored) {}
		File d = getExternalFilesDir(null);
		if (d == null) d = getFilesDir();
		return d;
	}

	private String stamp() {
		try {
			PackageInfo pi = getPackageManager().getPackageInfo(getPackageName(), 0);
			return pi.lastUpdateTime + ":" + pi.versionCode;
		} catch (Exception e) { return "0"; }
	}

	private void run() {
		try {
			File base = baseDir();
			File marker = new File(base, ".assets_stamp");
			boolean fresh = !marker.exists();
			String st = stamp();
			AssetManager am = getAssets();

			boolean done = marker.exists() && st.equals(readText(marker));
			if (!done) {
				List<String> files = new ArrayList<>();
				for (String r : ROOTS) walk(am, r, files);
				int total = files.size();
				setBar(0, total, "Installing game data...");
				for (int i = 0; i < total; i++) {
					String p = files.get(i);
					copy(am, p, new File(base, p));
					if ((i & 15) == 0) setBar(i, total, "Installing game data... " + i + "/" + total);
				}
				writeText(marker, st);
			}

			setBar(0, 1, "Checking game data...");
			File media = mediaDir();
			for (String r : ROOTS) syncDir(new File(media, r), new File(base, r), fresh);

			for (String r : ROOTS) {
				if (!hasData(new File(base, r))) {
					ui.post(() -> {
						status.setText("No game data found.\n\nCopy your valve and cstrike folders to\n" + media.getAbsolutePath() + "\nthen open the app again.");
						bar.setVisibility(android.view.View.GONE);
					});
					marker.delete();
					return;
				}
			}
			ui.post(() -> showForm(base));
		} catch (Throwable t) {
			ui.post(() -> status.setText("Load failed:\n" + t));
		}
	}

	private void launch(File base, int fw, int fh) {
		Intent i = new Intent(this, XashActivity.class)
			.putExtra("gamedir", "cstrike")
			.putExtra("basedir", base.getAbsolutePath())
			.putExtra("gamelibdir", getApplicationInfo().nativeLibraryDir)
			.putExtra("argv", ARGS)
			.putExtra("package", getPackageName());
		if (fw > 0 && fh > 0) i.putExtra("fixedw", fw).putExtra("fixedh", fh);
		startActivity(i);
		finish();
	}

	/** Custom resolution: the game surface is rendered at WxH and scaled to the screen. */
	private void showForm(File base) {
		SharedPreferences sp = getSharedPreferences("csdroid", MODE_PRIVATE);
		DisplayMetrics dm = new DisplayMetrics();
		getWindowManager().getDefaultDisplay().getRealMetrics(dm);
		int nw = Math.max(dm.widthPixels, dm.heightPixels);
		int nh = Math.min(dm.widthPixels, dm.heightPixels);
		// default: classic 4:3 at screen height, stretched to fill the screen
		int dw = (nh * 4 / 3) & ~1;
		int dh = nh;

		root.removeAllViews();
		TextView title = new TextView(this);
		title.setTextColor(Color.rgb(220, 200, 120));
		title.setTextSize(18);
		title.setGravity(Gravity.CENTER);
		title.setText("Resolution (stretched to fill the screen)\n4:3 = " + dw + "x" + dh + ", empty = native " + nw + "x" + nh);
		root.addView(title);

		LinearLayout row = new LinearLayout(this);
		row.setOrientation(LinearLayout.HORIZONTAL);
		row.setGravity(Gravity.CENTER);
		row.setPadding(0, 32, 0, 32);
		EditText w = field(sp.getInt("fw", dw), "" + nw);
		EditText h = field(sp.getInt("fh", dh), "" + nh);
		TextView x = new TextView(this);
		x.setText("  x  ");
		x.setTextColor(Color.rgb(220, 200, 120));
		x.setTextSize(20);
		row.addView(w);
		row.addView(x);
		row.addView(h);
		root.addView(row);

		LinearLayout btns = new LinearLayout(this);
		btns.setOrientation(LinearLayout.HORIZONTAL);
		btns.setGravity(Gravity.CENTER);
		Button reset = new Button(this);
		reset.setText("Native");
		reset.setOnClickListener(v -> { w.setText(""); h.setText(""); });
		Button r43 = new Button(this);
		r43.setText("4:3");
		r43.setOnClickListener(v -> { w.setText(String.valueOf(dw)); h.setText(String.valueOf(dh)); });
		Button play = new Button(this);
		play.setText("Play");
		play.setOnClickListener(v -> {
			int fw = parse(w), fh = parse(h);
			if (fw <= 0 || fh <= 0) { fw = 0; fh = 0; }
			sp.edit().putInt("fw", fw).putInt("fh", fh).apply();
			launch(base, fw, fh);
		});
		btns.addView(reset);
		btns.addView(r43);
		btns.addView(play);
		root.addView(btns);
	}

	private EditText field(int value, String hint) {
		EditText e = new EditText(this);
		e.setInputType(InputType.TYPE_CLASS_NUMBER);
		e.setEms(5);
		e.setGravity(Gravity.CENTER);
		e.setTextColor(Color.WHITE);
		e.setHintTextColor(Color.GRAY);
		e.setHint(hint);
		e.setSingleLine(true);
		if (value > 0) e.setText(String.valueOf(value));
		return e;
	}

	// 0 if empty/invalid, otherwise clamped to a sane range
	private static int parse(EditText e) {
		try {
			int v = Integer.parseInt(e.getText().toString().trim());
			return Math.max(160, Math.min(v, 8192));
		} catch (Exception ex) { return 0; }
	}

	private void setBar(int v, int max, String s) {
		ui.post(() -> { bar.setMax(max); bar.setProgress(v); status.setText(s); });
	}

	private static void walk(AssetManager am, String path, List<String> out) throws Exception {
		String[] kids = am.list(path);
		if (kids == null || kids.length == 0) {
			// file (or empty dir); skip placeholders
			if (!path.endsWith(".keep")) {
				try (InputStream in = am.open(path)) { out.add(path); } catch (Exception ignored) {}
			}
			return;
		}
		for (String k : kids) walk(am, path + "/" + k, out);
	}

	private void copy(AssetManager am, String asset, File dst) throws Exception {
		if (dst.exists() && KEEP.contains(dst.getName())) return;
		File parent = dst.getParentFile();
		if (parent != null) parent.mkdirs();
		try (InputStream in = am.open(asset); OutputStream out = new FileOutputStream(dst)) {
			byte[] buf = new byte[1 << 16];
			int n;
			while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
		}
	}

	/** Copy new/changed files from the media folder into the private game dir. */
	private void syncDir(File src, File dst, boolean fresh) {
		File[] kids = src.listFiles();
		if (kids == null) return;
		for (File k : kids) {
			String n = k.getName();
			if (n.startsWith(".")) continue;
			File d = new File(dst, n);
			if (k.isDirectory()) { syncDir(k, d, fresh); continue; }
			boolean keep = KEEP.contains(n);
			boolean doCopy;
			if (!d.exists()) doCopy = true;
			else if (keep) doCopy = fresh;
			else doCopy = k.lastModified() > d.lastModified() + 2000;
			if (!doCopy) continue;
			ui.post(() -> status.setText("Importing " + n + "..."));
			try { copyFile(k, d); } catch (Exception ignored) {}
		}
	}

	private static void copyFile(File src, File dst) throws Exception {
		File parent = dst.getParentFile();
		if (parent != null) parent.mkdirs();
		try (InputStream in = new java.io.FileInputStream(src); OutputStream out = new FileOutputStream(dst)) {
			byte[] buf = new byte[1 << 16];
			int n;
			while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
		}
	}

	private static boolean hasData(File dir) {
		File[] f = dir.listFiles();
		if (f == null) return false;
		for (File x : f) if (!x.getName().startsWith(".")) return true;
		return false;
	}

	private static String readText(File f) {
		try (InputStream in = new java.io.FileInputStream(f)) {
			return new String(in.readAllBytes()).trim();
		} catch (Exception e) { return ""; }
	}

	private static void writeText(File f, String s) throws Exception {
		try (FileOutputStream o = new FileOutputStream(f)) { o.write(s.getBytes()); }
	}
}
