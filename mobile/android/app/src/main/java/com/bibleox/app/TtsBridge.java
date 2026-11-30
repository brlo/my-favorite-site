package com.bibleox.app;

import android.os.Handler;
import android.os.Looper;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.webkit.JavascriptInterface;
import org.json.JSONArray;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Queue;
import java.util.UUID;

// Прямой мост к системному синтезу речи. Не зависит от Capacitor-плагина:
// кнопка сразу получает ответ, а ошибка (нет движка, нет языка) уходит в JS.
public class TtsBridge {
    private final MainActivity activity;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Queue<Request> pending = new ArrayDeque<>();

    private TextToSpeech tts;
    private volatile boolean ready = false;
    private volatile boolean failed = false;
    private String lastId = null;

    private static class Request {
        final String json;
        final String lang;
        final float rate;

        Request(String json, String lang, float rate) {
            this.json = json;
            this.lang = lang;
            this.rate = rate;
        }
    }

    public TtsBridge(MainActivity activity) {
        this.activity = activity;
        this.tts = new TextToSpeech(activity, status -> main.post(() -> {
            if (tts == null) return;
            if (status == TextToSpeech.SUCCESS) {
                ready = true;
                tts.setOnUtteranceProgressListener(new UtteranceProgressListener() {
                    @Override
                    public void onStart(String utteranceId) {}

                    @Override
                    public void onDone(String utteranceId) {
                        main.post(() -> onDone(utteranceId));
                    }

                    @Override
                    public void onError(String utteranceId) {
                        main.post(() -> error("failed"));
                    }
                });
                flushPending();
            } else {
                failed = true;
                boolean waiting;
                synchronized (pending) {
                    waiting = !pending.isEmpty();
                }
                // не показываем тост при старте приложения, только по нажатию
                if (waiting) error("unavailable");
            }
        }));
    }

    @JavascriptInterface
    public boolean speakAll(String json, String lang, float rate) {
        if (failed) return false;
        main.post(() -> {
            if (!ready) {
                synchronized (pending) {
                    pending.add(new Request(json, lang, rate));
                }
                return;
            }
            if (!speakNow(json, lang, rate)) error("unsupported");
        });
        return true;
    }

    @JavascriptInterface
    public String status() {
        if (failed) return "unavailable";
        return ready ? "ready" : "loading";
    }

    @JavascriptInterface
    public void stop() {
        synchronized (pending) {
            pending.clear();
        }
        main.post(() -> {
            if (tts != null) tts.stop();
            lastId = null;
        });
    }

    private void flushPending() {
        List<Request> requests;
        synchronized (pending) {
            requests = new ArrayList<>(pending);
            pending.clear();
        }
        for (Request request : requests) {
            if (!speakNow(request.json, request.lang, request.rate)) {
                error("unsupported");
                return;
            }
        }
    }

    private boolean speakNow(String json, String lang, float rate) {
        if (tts == null) return false;
        JSONArray chunks;
        try {
            chunks = new JSONArray(json);
        } catch (Exception e) {
            return false;
        }
        if (chunks.length() == 0) return false;

        if (!applyLanguage(lang)) return false;

        tts.stop();
        lastId = null;
        for (int i = 0; i < chunks.length(); i++) {
            String text = chunks.optString(i, "");
            if (text.isEmpty()) continue;
            String id = UUID.randomUUID().toString();
            lastId = id;
            int result = tts.speak(text, TextToSpeech.QUEUE_ADD, null, id);
            if (result == TextToSpeech.ERROR) return false;
        }
        return lastId != null;
    }

    // Регион может быть не установлен, а базовый язык — работать (ru-RU -> ru).
    private boolean applyLanguage(String lang) {
        int result = tts.setLanguage(Locale.forLanguageTag(lang));
        if (result == TextToSpeech.LANG_MISSING_DATA || result == TextToSpeech.LANG_NOT_SUPPORTED) {
            String base = lang.split("-")[0];
            if (!base.equals(lang)) {
                result = tts.setLanguage(Locale.forLanguageTag(base));
            }
        }
        return result != TextToSpeech.LANG_MISSING_DATA && result != TextToSpeech.LANG_NOT_SUPPORTED;
    }

    private void onDone(String utteranceId) {
        if (lastId != null && lastId.equals(utteranceId)) {
            lastId = null;
            evaluate("window.__onTtsEnded && window.__onTtsEnded()");
        }
    }

    private void error(String code) {
        evaluate("window.__onTtsError && window.__onTtsError('" + code + "')");
    }

    private void evaluate(String js) {
        main.post(() -> {
            if (activity.getBridge() == null || activity.getBridge().getWebView() == null) return;
            activity.getBridge().getWebView().evaluateJavascript(js, null);
        });
    }

    public void destroy() {
        main.post(() -> {
            if (tts != null) {
                tts.stop();
                tts.shutdown();
                tts = null;
            }
        });
    }
}
