package com.bibleox.app;

import android.os.Bundle;
import android.view.KeyEvent;
import android.webkit.JavascriptInterface;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {

    // Включается только из режима чтения, когда ничего не играет.
    private volatile boolean volumePaging = false;
    private TtsBridge ttsBridge;

    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(BrightnessPlugin.class);
        super.onCreate(savedInstanceState);
        getBridge().getWebView().addJavascriptInterface(new ReaderBridge(), "AndroidReader");
        ttsBridge = new TtsBridge(this);
        getBridge().getWebView().addJavascriptInterface(ttsBridge, "AndroidTts");
    }

    public class ReaderBridge {
        @JavascriptInterface
        public void setVolumePaging(boolean enabled) {
            volumePaging = enabled;
        }
    }

    @Override
    public void onDestroy() {
        if (ttsBridge != null) ttsBridge.destroy();
        super.onDestroy();
    }

    @Override
    public boolean dispatchKeyEvent(KeyEvent event) {
        if (volumePaging) {
            int key = event.getKeyCode();
            if (key == KeyEvent.KEYCODE_VOLUME_DOWN || key == KeyEvent.KEYCODE_VOLUME_UP) {
                // В режиме листания забираем и нажатие, и отпускание: иначе
                // система успевает показать свою шкалу громкости.
                if (event.getAction() == KeyEvent.ACTION_DOWN) {
                    int direction = key == KeyEvent.KEYCODE_VOLUME_DOWN ? 1 : -1;
                    getBridge().getWebView().evaluateJavascript(
                        "window.__onVolumeKey && window.__onVolumeKey(" + direction + ")", null);
                }
                return true;
            }
        }
        return super.dispatchKeyEvent(event);
    }
}
