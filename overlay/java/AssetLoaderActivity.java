package su.xash.engine;

import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.res.AssetManager;
import android.graphics.Color;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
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
		"config.cfg", "userconfig.cfg", "opengl.cfg", "video.cfg", "listenserver.cfg"));

	private final Handler ui = new Handler(Looper.getMainLooper());
	private TextView status;
	private ProgressBar bar;

	@Override
	protected void onCreate(Bundle b) {
		super.onCreate(b);
		LinearLayout l = new LinearLayout(this);
		l.setOrientation(LinearLayout.VERTICAL);
		l.setGravity(Gravity.CENTER);
		l.setPadding(48, 48, 48, 48);
		l.setBackgroundColor(Color.rgb(40, 44, 30));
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

	private File baseDir() {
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

			for (String r : ROOTS) {
				if (!hasData(new File(base, r))) {
					ui.post(() -> {
						status.setText("No game data found.\n\nOpen this APK in MT Manager, add your files to\nassets/valve/ and assets/cstrike/,\nthen save and sign it.");
						bar.setVisibility(android.view.View.GONE);
					});
					marker.delete();
					return;
				}
			}
			ui.post(() -> launch(base));
		} catch (Throwable t) {
			ui.post(() -> status.setText("Load failed:\n" + t));
		}
	}

	private void launch(File base) {
		startActivity(new Intent(this, XashActivity.class)
			.putExtra("gamedir", "cstrike")
			.putExtra("basedir", base.getAbsolutePath())
			.putExtra("gamelibdir", getApplicationInfo().nativeLibraryDir)
			.putExtra("argv", ARGS)
			.putExtra("package", getPackageName()));
		finish();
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
