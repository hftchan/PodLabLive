# PodLab Live 0.4

A retro ten-band equalizer for iOS 27. Start with the **Player** package for files. The **Live** package also contains a Media Device extension for compatible apps. Both GitHub artifacts are unsigned. Neither controls AirPods firmware.

## Listen

1. Connect Bluetooth headphones and start at low volume. Leave AirPods hardware EQ on Recommended when using a correction profile.
2. Tap **Open music** and choose an unprotected local mono or stereo file. **Loop** repeats up to the first minute. Files also accepts wired headphones. No files leave the phone.
3. Use the preset name to select Harman 2025, Neutral, Neutral · Off, Flat, Soft treble, Voice, Warm tape or Bass lift. The first three are modeled for AirPods Pro 3. Use Neutral · Off only with noise control off. The app cannot detect listening mode.
4. Tap a fader and adjust gain, center frequency, filter type or Q. Turn individual filters off for comparison. The screen shows the filter response within ±12 dB. L/R meters show digital output peaks, not hearing exposure.
5. **Tune** adjusts nearby peaks in response to feedback. If there are no nearby active peaks, it can repurpose a band. Copy the mix to the other slot before experimenting. **A ⇄ B** swaps independent settings. **EQ Off** preserves the current balance and preamp. Auto headroom estimates peak gain and adds a 1 dB margin. It cannot guarantee no clipping or equal perceived loudness.
6. **Save** stores a named copy on the phone. The two slots also persist. **Library** imports and exports Equalizer APO text with up to ten PK, LSC and HSC filters (20–20,000 Hz, ±12 dB, Q 0.2–10). Export includes effective preamp. Balance and bypass stay local. Use a unique name to avoid overwriting a saved copy.

## Live route • experimental

For hardware testing use Xcode 27, an iOS 27 device and profiles authorizing the [Media Device Sharing Extension entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.media-device-extension). LiveContainer cannot register the extension. Use Files there. Re-signing an IPA alone does not grant the capability.

With the extension installed, select Live route in the app and choose PodLab Live in Control Center while playing supported media. Check that the frame counter advances and the output is your Bluetooth device. Switching to Files closes the receiver. Disconnect, interruptions, background playback, video fallback and feedback prevention need physical device testing. The live link uses a local IPv4 loopback socket without peer authentication. Do not use with sensitive audio. No recording is stored.

## Development

Run `xcodegen generate`, open PodLabLive.xcodeproj and select a signing team for both targets. If changing identifiers, keep the protocol in the extension plist, entitlement and Swift declaration identical. The host requests an empty protocol list following the reference project's audio-session guidance. The workflow generates an unsigned device build and a separate player archive with the extension omitted.

Run `python3 test_dsp.py` with NumPy and a C11 compiler. The fixed 48 kHz stereo kernel crossfades filter configurations, uses independent left and right state and applies the same response to both channels. Source profiles in Presets are loaded at runtime. The experimental corrections were fitted using [Earphones Archive](https://earphonesarchive.squig.link/) B&K 5128 measurements and are not personal calibrations.

Routing code adapted from nemut.ai's [iOS 27 Media Device Passthrough](https://github.com/satomasahiro2005/ios27-media-device-passthrough/tree/0ed6091ec6e82d5aa9fb4320bef7a083260f6a0f), MIT-0. See NOTICE-MIT-0.
