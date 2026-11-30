package com.bibleox.app;

import android.view.WindowManager;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

// Яркость окна приложения: 0.2..1, без разрешений и без изменения
// системной яркости. Значение приходит из настроек чтения.
@CapacitorPlugin(name = "Brightness")
public class BrightnessPlugin extends Plugin {

    @PluginMethod
    public void set(PluginCall call) {
        Float value = call.getFloat("value");
        float brightness = value == null ? -1f : Math.max(0.2f, Math.min(1f, value));
        getActivity().runOnUiThread(() -> {
            WindowManager.LayoutParams params = getActivity().getWindow().getAttributes();
            params.screenBrightness = brightness;
            getActivity().getWindow().setAttributes(params);
            call.resolve();
        });
    }
}
