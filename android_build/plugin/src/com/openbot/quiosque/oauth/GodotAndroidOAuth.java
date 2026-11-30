package com.openbot.quiosque.oauth;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import java.util.Collections;
import java.util.HashSet;
import java.util.Set;

public class GodotAndroidOAuth extends GodotPlugin {
    private Activity activity;
    private String authCallbackScheme = "com.openbot.quiosque";

    public GodotAndroidOAuth(Godot godot) {
        super(godot);
        activity = godot.getActivity();
    }

    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> signals = new HashSet<>();
        signals.add(new SignalInfo("oauth_callback", String.class, String.class));
        return signals;
    }

    public void onResume() {
        Intent intent = activity.getIntent();
        if (intent != null && intent.getData() != null) {
            Uri data = intent.getData();
            if (data != null && authCallbackScheme.equals(data.getScheme())) {
                String accessToken = data.getQueryParameter("access_token");
                String refreshToken = data.getQueryParameter("refresh_token");
                if (accessToken != null) {
                    emitSignal("oauth_callback", accessToken, refreshToken != null ? refreshToken : "");
                }
                activity.setIntent(new Intent());
            }
        }
    }

    public void onNewIntent(Intent intent) {
        activity.setIntent(intent);
        onResume();
    }
}
