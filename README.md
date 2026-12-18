# PodLab Live 0.3 • source prototype

This project targets supported iOS 27 media streams selected in the system route picker. It has no AirPods hardware writer, microphone capture or music library. The intended signal path is the Media Device extension → local IPv4 loopback → 48 kHz stereo EQ → AVAudioEngine → Bluetooth A2DP. The link uses the upstream sample's local-only socket without peer authentication. This needs hardening before distribution. No media is written to disk.

## Build status

The C kernel was compiled on Linux. Python/NumPy tests checked impulse responses, stereo isolation and repeated switches. The Swift syntax and plist files were parsed. The GitHub Actions workflow builds an unsigned device IPA. Playback is unverified on iOS. This project needs Xcode 27 with the iPhoneOS SDK, XcodeGen, a physical iOS 27 device and provisioning for Apple's Media Device Sharing Extension capability. Ordinary IPA re-signing alone does not establish this capability.

Run `xcodegen generate` in this directory and open PodLabLive.xcodeproj. Choose a team for both targets. If changing identifiers, keep the protocol in the extension's Info.plist, entitlement and Swift declaration identical. The host requests an empty protocol list following the reference project's audio-session guidance. Verify both signed entitlements against the profiles and test actual route selection before distributing. Apple documents the entitlement for both targets at https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.media-device-extension .

## First device checks

Connect AirPods, set the hardware to Recommended and leave other software EQ off. Open PodLab Live, start media and choose PodLab Live from Control Center at low volume. Confirm frames advance and output is Bluetooth. Verify route loss, interruptions, background playback, video fallback and feedback prevention on hardware. Any Bluetooth A2DP output can match the guard. Stop playback if uncomfortable.

Flat retains −6 dB of gain reduction. All three correction presets use the same preamp, so Flat avoids a sudden six-decibel gain increase. Filter changes can still affect loudness. The Harman and Off file preamps have been reduced by another 0.3 and 0.2 dB respectively for this comparison. No automatic mode detection. No Pixel Buds Pro 2 measurement was used.

## Reproduce

From this directory run `python3 generate.py` then `python3 test_dsp.py` with NumPy and a C11 compiler. Preset inputs are under Presets. The generated coefficients are included so the native build needs no Python runtime.

Routing code adapted from nemut.ai's [iOS 27 Media Device Passthrough](https://github.com/satomasahiro2005/ios27-media-device-passthrough/tree/0ed6091ec6e82d5aa9fb4320bef7a083260f6a0f), MIT-0. See NOTICE-MIT-0. PodLab replaces the sample filter and screen, adds route checks, and uses its own protocol, port and device identifier.
