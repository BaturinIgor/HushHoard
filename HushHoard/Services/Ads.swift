//
//  Ads.swift
//  Rewarded ads only (Igor, Dec 16: no interstitials at launch). Consent first (UMP), non-personalised (no ATT),
//  then the SDK starts and one rewarded ad is kept loaded. Without the SDK every call fails softly.
//  GoogleMobileAds v12+ Swift names (RewardedAd, Request, MobileAds.shared); UMP 3.x names.
//

import Foundation
import UIKit
import Combine
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif
#if canImport(UserMessagingPlatform)
import UserMessagingPlatform
#endif

enum AdUnit {
    #if DEBUG
    static let rewarded = "ca-app-pub-3940256099942544/1712485313"      // Google test unit
    #else
    static let rewarded = "ca-app-pub-9867750696429328/7293693629"
    #endif
    /// Ready for later; interstitials are switched off.
    static let interstitialEnabled = false
}

final class Ads: NSObject, ObservableObject {
    static let shared = Ads()
    @Published private(set) var rewardedReady = false
    private(set) var started = false
    /// Failed loads in a row: retries wait 30, 60, 120 s and then stop until the app is opened again.
    private var failures = 0
    private var loading = false
    private var placement = ""
    private var onReward: ((Bool) -> Void)?
    private var earned = false

    #if canImport(GoogleMobileAds)
    private var rewarded: RewardedAd?
    #endif

    /// Consent form (EU etc.) → SDK start. Called once at launch.
    func bootstrap() {
        guard !Services.isTesting, !asking else { return }
        if started { retryIfIdle(); return }
        asking = true
        #if canImport(UserMessagingPlatform)
        let params = RequestParameters()
        ConsentInformation.shared.requestConsentInfoUpdate(with: params) { [weak self] _ in
            DispatchQueue.main.async {
                guard let vc = Self.topVC() else { self?.startIfAllowed(); return }
                ConsentForm.loadAndPresentIfRequired(from: vc) { _ in
                    DispatchQueue.main.async { self?.startIfAllowed() }
                }
            }
        }
        #else
        startIfAllowed()
        #endif
    }

    private var asking = false

    private func startIfAllowed() {
        asking = false
        #if canImport(UserMessagingPlatform)
        guard ConsentInformation.shared.canRequestAds else { return }
        #endif
        guard !started else { return }
        started = true
        Services.consent(ads: true)
        Cloud.shared.flush()   // progress held back until the consent answer was known
        #if canImport(GoogleMobileAds)
        // The store rating is 4+ / 9+: only ads rated for everyone.
        MobileAds.shared.requestConfiguration.maxAdContentRating = .general
        MobileAds.shared.start { [weak self] _ in self?.load() }
        #endif
    }

    /// Back in the app with no ad loaded and no retry running: try again from the first step.
    private func retryIfIdle() {
        #if canImport(GoogleMobileAds)
        guard rewarded == nil, !loading else { return }
        failures = 0
        load()
        #endif
    }

    /// "Privacy" in Settings: Google's form to change the ad consent (required for EU players).
    func showPrivacyOptions() {
        #if canImport(UserMessagingPlatform)
        guard let vc = Self.topVC() else { return }
        ConsentForm.presentPrivacyOptionsForm(from: vc) { _ in
            Services.consent(ads: ConsentInformation.shared.canRequestAds)
            Cloud.shared.flush()
        }
        #endif
    }

    /// No App Tracking Transparency (Igor, Dec 16): ads are non-personalised, nothing is tracked across apps.
    func needsTracking(level: Int) -> Bool { false }

    private func load() {
        #if canImport(GoogleMobileAds)
        guard !loading else { return }
        loading = true
        let request = Request()
        let extras = Extras()
        extras.additionalParameters = ["npa": "1"]   // non-personalised ads only
        request.register(extras)
        RewardedAd.load(with: AdUnit.rewarded, request: request) { [weak self] ad, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.loading = false
                if let ad {
                    self.failures = 0
                    ad.fullScreenContentDelegate = self
                    // Ad revenue per impression for ARPDAU / LTV in Firebase, with the button that showed it.
                    ad.paidEventHandler = { [weak self] v in
                        Track.log("ad_impression", ["ad_platform": "admob", "ad_format": "rewarded", "placement": self?.placement ?? "",
                                                    "value": v.value.doubleValue, "currency": v.currencyCode])
                    }
                    self.rewarded = ad
                    self.rewardedReady = true
                } else {
                    self.rewardedReady = false
                    self.failures += 1
                    Track.log("ad_load_fail", ["error": String(describing: error?.localizedDescription ?? "").prefix(90).description, "n": self.failures])
                    // 30, 60, 120 s, then rest: an endless retry drains the battery of a phone without network.
                    guard self.failures <= 3 else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 30 * pow(2, Double(self.failures - 1))) { self.load() }
                }
            }
        }
        #endif
    }

    /// Shows a rewarded ad. `done(true)` only when the reward was earned.
    func showRewarded(placement: String, done: @escaping (Bool) -> Void) {
        #if canImport(GoogleMobileAds)
        guard onReward == nil else { return }   // a second tap while the video opens
        guard let ad = rewarded, let vc = Self.topVC() else {
            bootstrap()   // not started yet: ask consent; started with nothing loaded: try loading again
            Track.ad("not_ready", placement: placement)
            done(false); return
        }
        Track.ad("show", placement: placement)
        self.placement = placement
        earned = false
        onReward = { ok in
            if ok { Track.ad("reward", placement: placement) }
            done(ok)
        }
        ad.present(from: vc) { [weak self] in self?.earned = true }
        #else
        done(false)
        #endif
    }

    static func topVC() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        var vc = scene?.windows.first { $0.isKeyWindow }?.rootViewController ?? scene?.windows.first?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }
}

#if canImport(GoogleMobileAds)
extension Ads: FullScreenContentDelegate {
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        rewarded = nil
        rewardedReady = false
        let ok = earned
        DispatchQueue.main.async { self.onReward?(ok); self.onReward = nil }
        load()
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        rewarded = nil
        rewardedReady = false
        DispatchQueue.main.async { self.onReward?(false); self.onReward = nil }
        load()
    }
}
#endif
