package com.dawnwell.hushhoard.calm;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import android.media.AudioAttributes;
import android.media.AudioManager;
import android.media.MediaPlayer;
import android.media.SoundPool;
import android.os.Bundle;
import android.os.Handler;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import java.util.HashMap;

/** One full-screen page with the game; saves and sound are handled here. */
public class MainActivity extends Activity {
    private static final long AWAKE_MS = 5 * 60 * 1000;
    private WebView web;
    private MediaPlayer music;
    private SoundPool pool;
    private final HashMap<String, Integer> sounds = new HashMap<String, Integer>();
    private SharedPreferences prefs;
    private boolean musicOn = false, resumed = false;
    private final Handler handler = new Handler();
    private final Runnable letSleep = new Runnable() {
        @Override public void run() { getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); }
    };

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        prefs = getSharedPreferences("calm", Context.MODE_PRIVATE);
        setVolumeControlStream(AudioManager.STREAM_MUSIC);
        loadSounds();

        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(0xFF1A1412);
        // New Androids draw apps under the system bars: keep the game between them.
        root.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener() {
            @Override public WindowInsets onApplyWindowInsets(View v, WindowInsets in) {
                v.setPadding(in.getSystemWindowInsetLeft(), in.getSystemWindowInsetTop(),
                             in.getSystemWindowInsetRight(), in.getSystemWindowInsetBottom());
                return in.consumeSystemWindowInsets();
            }
        });
        web = new WebView(this);
        web.setBackgroundColor(0xFF1A1412);
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        web.setVerticalScrollBarEnabled(false);
        web.setHorizontalScrollBarEnabled(false);
        web.setHapticFeedbackEnabled(false);
        web.setLongClickable(false);
        web.setOnLongClickListener(new View.OnLongClickListener() {
            @Override public boolean onLongClick(View v) { return true; }
        });
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setTextZoom(100);               // texts are already large; the system scale would break the layout
        s.setSupportZoom(false);
        s.setAllowFileAccess(true);
        web.setWebViewClient(new WebViewClient());
        web.addJavascriptInterface(new Bridge(), "Native");
        root.addView(web, new FrameLayout.LayoutParams(-1, -1));
        setContentView(root);
        web.loadUrl("file:///android_asset/index.html");
    }

    private void loadSounds() {
        pool = new SoundPool.Builder().setMaxStreams(4).setAudioAttributes(new AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()).build();
        sounds.put("pick", pool.load(this, R.raw.pick, 1));
        sounds.put("drop", pool.load(this, R.raw.drop, 1));
        sounds.put("match", pool.load(this, R.raw.match, 1));
        sounds.put("undo", pool.load(this, R.raw.undo, 1));
        sounds.put("sparkle", pool.load(this, R.raw.sparkle, 1));
        sounds.put("fanfare", pool.load(this, R.raw.fanfare, 1));
    }

    private void updateMusic() {
        try {
            if (musicOn && resumed) {
                if (music == null) {
                    music = MediaPlayer.create(this, R.raw.music);
                    if (music == null) return;
                    music.setLooping(true);
                    music.setVolume(0.35f, 0.35f);
                }
                music.start();
            } else if (music != null && music.isPlaying()) music.pause();
        } catch (IllegalStateException e) { music = null; }
    }

    /** The screen stays on while the game is being played and for five minutes after the last touch. */
    private void stayAwake() {
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        handler.removeCallbacks(letSleep);
        handler.postDelayed(letSleep, AWAKE_MS);
    }

    @Override public boolean dispatchTouchEvent(MotionEvent e) {
        if (e.getActionMasked() == MotionEvent.ACTION_DOWN) stayAwake();
        return super.dispatchTouchEvent(e);
    }

    @Override protected void onResume() { super.onResume(); resumed = true; web.onResume(); updateMusic(); stayAwake(); }

    @Override protected void onPause() {
        resumed = false; updateMusic(); web.onPause();
        handler.removeCallbacks(letSleep); letSleep.run();
        super.onPause();
    }

    @Override protected void onDestroy() {
        if (music != null) { music.release(); music = null; }
        pool.release();
        web.destroy();
        super.onDestroy();
    }

    @Override public void onBackPressed() {
        web.evaluateJavascript("window.onBack?onBack():false", new ValueCallback<String>() {
            @Override public void onReceiveValue(String v) { if (!"true".equals(v)) moveTaskToBack(true); }
        });
    }

    private final class Bridge {
        @JavascriptInterface public String load() { return prefs.getString("save", null); }
        @JavascriptInterface public void save(String json) { prefs.edit().putString("save", json).apply(); }
        @JavascriptInterface public void sfx(String name) {
            Integer id = sounds.get(name);
            if (id != null) pool.play(id, 0.6f, 0.6f, 1, 0, 1f);
        }
        @JavascriptInterface public void music(final boolean on) {
            runOnUiThread(new Runnable() { @Override public void run() { musicOn = on; updateMusic(); } });
        }
    }
}
