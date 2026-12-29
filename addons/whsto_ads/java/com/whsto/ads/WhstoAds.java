package com.whsto.ads;

import android.app.Activity;
import android.os.Handler;
import android.os.Looper;
import androidx.annotation.NonNull;
import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;
import java.util.HashSet;
import java.util.Set;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

/** Rewarded ads for the game: ask consent, keep one ad loaded, show it, report whether it was earned. */
public class WhstoAds extends GodotPlugin {
    private static final long RETRY_MS = 30_000;
    private final Handler main = new Handler(Looper.getMainLooper());
    private String unit = "";
    private RewardedAd ad;
    private boolean started, loading, earned;

    public WhstoAds(Godot godot) { super(godot); }

    @NonNull @Override public String getPluginName() { return "WhstoAds"; }

    @NonNull @Override public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> s = new HashSet<>();
        s.add(new SignalInfo("ad_ready", Boolean.class));
        s.add(new SignalInfo("ad_closed", Boolean.class));
        return s;
    }

    /** In test mode Google's sample ads are used and no consent form exists, so consent is skipped. */
    @UsedByGodot public void start(final String unitId, final boolean test) {
        main.post(() -> {
            Activity a = getActivity();
            if (a == null || !unit.isEmpty()) return;
            unit = unitId;
            if (test) { begin(); return; }
            ConsentInformation info = UserMessagingPlatform.getConsentInformation(a);
            info.requestConsentInfoUpdate(a, new ConsentRequestParameters.Builder().build(),
                () -> UserMessagingPlatform.loadAndShowConsentFormIfRequired(a, e -> { if (info.canRequestAds()) begin(); }),
                e -> { if (info.canRequestAds()) begin(); });
            if (info.canRequestAds()) begin();
        });
    }

    private void begin() {
        if (started) return;
        started = true;
        MobileAds.initialize(getActivity(), s -> main.post(this::load));
    }

    private void load() {
        Activity a = getActivity();
        if (a == null || ad != null || loading) return;
        loading = true;
        RewardedAd.load(a, unit, new AdRequest.Builder().build(), new RewardedAdLoadCallback() {
            @Override public void onAdLoaded(@NonNull RewardedAd loaded) { loading = false; ad = loaded; emitSignal("ad_ready", true); }
            @Override public void onAdFailedToLoad(@NonNull LoadAdError e) { loading = false; emitSignal("ad_ready", false); main.postDelayed(WhstoAds.this::load, RETRY_MS); }
        });
    }

    @UsedByGodot public void show() {
        main.post(() -> {
            Activity a = getActivity();
            if (a == null || ad == null) { emitSignal("ad_closed", false); return; }
            earned = false;
            RewardedAd current = ad;
            ad = null;
            emitSignal("ad_ready", false);
            current.setFullScreenContentCallback(new FullScreenContentCallback() {
                @Override public void onAdDismissedFullScreenContent() { emitSignal("ad_closed", earned); load(); }
                @Override public void onAdFailedToShowFullScreenContent(@NonNull AdError e) { emitSignal("ad_closed", false); load(); }
            });
            current.show(a, reward -> earned = true);
        });
    }
}
