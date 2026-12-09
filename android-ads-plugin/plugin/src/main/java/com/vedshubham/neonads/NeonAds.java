package com.vedshubham.neonads;

import android.app.Activity;
import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.ViewGroup;
import android.widget.FrameLayout;

import java.util.Calendar;

import androidx.annotation.NonNull;
import androidx.collection.ArraySet;
import androidx.core.content.FileProvider;

import java.io.File;

import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.AdSize;
import com.google.android.gms.ads.AdView;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.interstitial.InterstitialAd;
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.play.core.review.ReviewInfo;
import com.google.android.play.core.review.ReviewManager;
import com.google.android.play.core.review.ReviewManagerFactory;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.Set;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Shows AdMob full-screen ads for the game. GDScript calls start(), then
 * showInterstitial() / showRewarded(), and hears back through signals:
 * interstitial_closed, and rewarded_closed(earned).
 */
public class NeonAds extends GodotPlugin {
    private volatile InterstitialAd interstitial;
    private volatile RewardedAd rewarded;
    private String interstitialId = "";
    private String rewardedId = "";
    private boolean loadingInterstitial;
    private boolean loadingRewarded;
    private boolean earned;

    public NeonAds(Godot godot) {
        super(godot);
    }

    @NonNull
    @Override
    public String getPluginName() {
        return "NeonAds";
    }

    @NonNull
    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> signals = new ArraySet<>();
        signals.add(new SignalInfo("interstitial_closed"));
        signals.add(new SignalInfo("rewarded_closed", Boolean.class));
        return signals;
    }

    private ConsentInformation consent;
    private final AtomicBoolean adsStarted = new AtomicBoolean(false);
    private String pendingBannerId = "";
    private boolean pendingBannerTop;
    private boolean pendingBannerVisible;

    /**
     * Asks Google's consent tool (UMP) first: in the UK, EEA and other regions that
     * need it, this shows the consent form once. Ads start only when consent allows.
     */
    @UsedByGodot
    public void start(String interstitialUnit, String rewardedUnit) {
        interstitialId = interstitialUnit;
        rewardedId = rewardedUnit;
        Activity activity = getActivity();
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            consent = UserMessagingPlatform.getConsentInformation(activity);
            consent.requestConsentInfoUpdate(activity, new ConsentRequestParameters.Builder().build(),
                    () -> UserMessagingPlatform.loadAndShowConsentFormIfRequired(activity, error -> startAds()),
                    error -> startAds());
            // Consent from an earlier session: no need to wait for the update.
            startAds();
        });
    }

    private void startAds() {
        Activity activity = getActivity();
        if (activity == null || consent == null || !consent.canRequestAds()) return;
        if (!adsStarted.compareAndSet(false, true)) return;
        activity.runOnUiThread(() -> {
            MobileAds.initialize(activity, status -> { });
            loadInterstitial();
            loadRewarded();
            if (pendingBannerVisible) showBanner(pendingBannerId, pendingBannerTop);
        });
    }

    /** True where the law requires a way to change ad consent (show a Privacy settings button). */
    @UsedByGodot
    public boolean isPrivacyOptionsRequired() {
        return consent != null && consent.getPrivacyOptionsRequirementStatus()
                == ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED;
    }

    /**
     * Google Play's own rating card, shown over the game. Google decides whether it actually
     * appears (it limits how often a player sees it), and nothing tells us if they rated.
     */
    @UsedByGodot
    public void requestReview() {
        Activity activity = getActivity();
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            ReviewManager manager = ReviewManagerFactory.create(activity);
            manager.requestReviewFlow().addOnCompleteListener(task -> {
                if (task.isSuccessful()) {
                    ReviewInfo info = task.getResult();
                    manager.launchReviewFlow(activity, info);
                }
            });
        });
    }

    /**
     * Opens Android's share sheet (WhatsApp, Instagram, ...) with a picture saved by the game
     * in its own files folder, plus a line of text. Falls back to text only if the picture is missing.
     */
    @UsedByGodot
    public void shareImage(String path, String text) {
        Activity activity = getActivity();
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            Intent send = new Intent(Intent.ACTION_SEND);
            send.putExtra(Intent.EXTRA_TEXT, text);
            File file = new File(path);
            if (file.exists()) {
                Uri uri = FileProvider.getUriForFile(activity, activity.getPackageName() + ".neonshare", file);
                send.setType("image/png");
                send.putExtra(Intent.EXTRA_STREAM, uri);
                send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            } else {
                send.setType("text/plain");
            }
            try {
                activity.startActivity(Intent.createChooser(send, null));
            } catch (Exception ignored) {
                // no app can share; nothing to do
            }
        });
    }

    /** Opens Google's consent form again so the player can change their choice. */
    @UsedByGodot
    public void showPrivacyOptions() {
        Activity activity = getActivity();
        if (activity == null) return;
        activity.runOnUiThread(() -> UserMessagingPlatform.showPrivacyOptionsForm(activity, error -> startAds()));
    }

    @UsedByGodot
    public boolean isInterstitialReady() {
        return interstitial != null;
    }

    @UsedByGodot
    public boolean isRewardedReady() {
        return rewarded != null;
    }

    /** Returns false (and asks for a new ad) if none is loaded yet. */
    @UsedByGodot
    public boolean showInterstitial() {
        Activity activity = getActivity();
        InterstitialAd ad = interstitial;
        if (activity == null || ad == null) {
            if (activity != null) activity.runOnUiThread(this::loadInterstitial);
            return false;
        }
        interstitial = null;
        activity.runOnUiThread(() -> {
            ad.setFullScreenContentCallback(new FullScreenContentCallback() {
                @Override
                public void onAdDismissedFullScreenContent() {
                    send("interstitial_closed");
                    loadInterstitial();
                }

                @Override
                public void onAdFailedToShowFullScreenContent(@NonNull AdError error) {
                    send("interstitial_closed");
                    loadInterstitial();
                }
            });
            ad.show(activity);
        });
        return true;
    }

    /** Returns false (and asks for a new ad) if none is loaded yet. */
    @UsedByGodot
    public boolean showRewarded() {
        Activity activity = getActivity();
        RewardedAd ad = rewarded;
        if (activity == null || ad == null) {
            if (activity != null) activity.runOnUiThread(this::loadRewarded);
            return false;
        }
        rewarded = null;
        earned = false;
        activity.runOnUiThread(() -> {
            ad.setFullScreenContentCallback(new FullScreenContentCallback() {
                @Override
                public void onAdDismissedFullScreenContent() {
                    send("rewarded_closed", earned);
                    loadRewarded();
                }

                @Override
                public void onAdFailedToShowFullScreenContent(@NonNull AdError error) {
                    send("rewarded_closed", false);
                    loadRewarded();
                }
            });
            ad.show(activity, reward -> earned = true);
        });
        return true;
    }

    private void send(String signal, Object... args) {
        runOnRenderThread(() -> emitSignal(signal, args));
    }

    private void loadInterstitial() {
        Activity activity = getActivity();
        if (activity == null || interstitialId.isEmpty() || interstitial != null || loadingInterstitial) return;
        loadingInterstitial = true;
        InterstitialAd.load(activity, interstitialId, new AdRequest.Builder().build(), new InterstitialAdLoadCallback() {
            @Override
            public void onAdLoaded(@NonNull InterstitialAd ad) {
                interstitial = ad;
                loadingInterstitial = false;
                interstitialFails = 0;
            }

            @Override
            public void onAdFailedToLoad(@NonNull LoadAdError error) {
                loadingInterstitial = false;
                retryLater(true);
            }
        });
    }

    private void loadRewarded() {
        Activity activity = getActivity();
        if (activity == null || rewardedId.isEmpty() || rewarded != null || loadingRewarded) return;
        loadingRewarded = true;
        RewardedAd.load(activity, rewardedId, new AdRequest.Builder().build(), new RewardedAdLoadCallback() {
            @Override
            public void onAdLoaded(@NonNull RewardedAd ad) {
                rewarded = ad;
                loadingRewarded = false;
                rewardedFails = 0;
            }

            @Override
            public void onAdFailedToLoad(@NonNull LoadAdError error) {
                loadingRewarded = false;
                retryLater(false);
            }
        });
    }

    // A failed load used to leave the game without that ad until restart: try again
    // after 10 s, 20 s, 40 s ... up to 2 minutes.
    private final Handler retryHandler = new Handler(Looper.getMainLooper());
    private int rewardedFails = 0;
    private int interstitialFails = 0;

    private void retryLater(boolean isInterstitial) {
        int n = isInterstitial ? ++interstitialFails : ++rewardedFails;
        long delay = Math.min(120000L, 10000L * (1L << Math.min(n - 1, 4)));
        retryHandler.postDelayed(isInterstitial ? this::loadInterstitial : this::loadRewarded, delay);
    }

    // ------------------------------------------------------------ banner

    private AdView banner;
    private FrameLayout bannerBox;

    /** Shows a standard banner along the bottom (or top) edge of the screen, over the game. */
    @UsedByGodot
    public void showBanner(String unitId, boolean top) {
        Activity a = getActivity();
        if (a == null || unitId.isEmpty()) return;
        pendingBannerId = unitId;
        pendingBannerTop = top;
        pendingBannerVisible = true;
        if (!adsStarted.get()) return; // shown once consent allows ads
        a.runOnUiThread(() -> {
            if (banner == null) {
                banner = new AdView(a);
                banner.setAdUnitId(unitId);
                banner.setAdSize(AdSize.BANNER);
                bannerBox = new FrameLayout(a);
                a.addContentView(bannerBox, new FrameLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
                banner.loadAd(new AdRequest.Builder().build());
            }
            if (banner.getParent() == null) {
                bannerBox.addView(banner);
            }
            FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT,
                    Gravity.CENTER_HORIZONTAL | (top ? Gravity.TOP : Gravity.BOTTOM));
            banner.setLayoutParams(lp);
            banner.setVisibility(android.view.View.VISIBLE);
            banner.resume();
        });
    }

    @UsedByGodot
    public void hideBanner() {
        pendingBannerVisible = false;
        Activity a = getActivity();
        if (a == null) return;
        a.runOnUiThread(() -> {
            if (banner != null) {
                banner.setVisibility(android.view.View.GONE);
                banner.pause();
            }
        });
    }

    // ------------------------------------------------------------ reminders

    /** Asks for permission to show notifications (Android 13+ only; older phones allow it). */
    @UsedByGodot
    public void requestNotificationPermission() {
        Activity a = getActivity();
        if (a == null || Build.VERSION.SDK_INT < 33) {
            return;
        }
        if (a.checkSelfPermission("android.permission.POST_NOTIFICATIONS") != android.content.pm.PackageManager.PERMISSION_GRANTED) {
            a.runOnUiThread(() -> a.requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, 7001));
        }
    }

    /**
     * Replaces the reminders: one a day for the next titles.length days at about [hour]:00.
     * Called every time the game opens or goes to the background, so they stop by
     * themselves when the player hasn't played for that many days.
     */
    @UsedByGodot
    public void scheduleReminders(String[] titles, String[] bodies, int hour) {
        Activity a = getActivity();
        if (a == null) {
            return;
        }
        Context c = a.getApplicationContext();
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        if (am == null) {
            return;
        }
        for (int day = 1; day <= 7; day++) {
            am.cancel(reminder(c, day, "", ""));
        }
        for (int i = 0; i < titles.length && i < bodies.length; i++) {
            int day = i + 1;
            Calendar when = Calendar.getInstance();
            when.add(Calendar.DAY_OF_YEAR, day);
            when.set(Calendar.HOUR_OF_DAY, hour);
            when.set(Calendar.MINUTE, 0);
            when.set(Calendar.SECOND, 0);
            // inexact on purpose: no special alarm permission needed, and the OS can batch it
            am.set(AlarmManager.RTC_WAKEUP, when.getTimeInMillis(), reminder(c, day, titles[i], bodies[i]));
        }
    }

    private PendingIntent reminder(Context c, int day, String title, String body) {
        Intent i = new Intent(c, ReminderReceiver.class);
        i.putExtra("day", day);
        i.putExtra("title", title);
        i.putExtra("body", body);
        return PendingIntent.getBroadcast(c, 7100 + day, i, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }
}
