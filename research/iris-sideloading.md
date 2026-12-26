# Installing Swath on an iPhone through Iris

Checked on 2026-12-25 against Iris 0.9.36 for Windows (`Iris-Setup.exe` from the public release), Iris 0.9.24 for Mac (the installed copy), publik's public app feed and Mann's phone releases. The facts below come from reading those files, not from an install onto a phone.

## Conclusion

**No Mac companion app is needed.** "It's an actual Mac app" fits Iris itself: Iris is the desktop app, and it puts the phone app on the iPhone. A listing needs one thing, an `.ipa` attached to the latest GitHub release.

## How it works

1. publik reads the release and serves the file address to Iris as `iosIpaUrl` in `https://publikhq.com/api/iris/apps` (kneecap, Lunara, NoScroll and Nut AI all work this way).
2. Iris downloads the `.ipa`, signs in to Apple with the person's Apple ID, registers the iPhone, and gets a development certificate and a 7-day profile.
3. It signs the app and installs it over the cable, talking to Apple's own phone service on the computer.
4. It walks the person through Trust This Computer, Developer Mode, and trusting their Apple ID.

The `.ipa` is unsigned: `Payload/Swath.app` in a zip. Iris gives it a new bundle ID when needed and signs each part. Swath has no app extensions, so it needs one profile and uses one app ID.

| | Mac | Windows |
|---|---|---|
| Iris supports iPhone installs | Yes | Yes (Windows 10/11) |
| Needs Xcode | No, not for an app with an `.ipa` | No |
| Also needs | Nothing | Apple Devices, which Iris installs with winget from the Microsoft Store |
| Where signing runs | A small Linux box inside Iris, no network | Bundled Python and `rcodesign.exe` |
| Connection | USB cable only | USB cable only |

publik's older web page for Lunara says "a Windows PC cannot build an iPhone app". That is about building from source with Xcode. Installing a ready `.ipa` with Iris is a different path, and Iris for Windows has it.

## The 7 days

Apple's rule for free Apple IDs, not Iris's:

- The signed app opens for **7 days**. Then it needs signing again. Iris says: "Free Apple ID: the app works for 7 days. Install it again to renew."
- No sign of automatic renewal was found in Iris. Renewing is pressing install again with the cable in. Installing over the old copy keeps the app's data as long as the same Apple ID is used.
- At most 3 sideloaded apps on a phone at once, and a limited number of new app IDs a week.
- A paid Apple Developer account ($99 a year) signs for a year instead.
- iOS 16 and later needs Developer Mode on, which restarts the phone once.

AltStore and SideStore take the same `.ipa` and can renew it on their own.

## What the person should know

The Apple ID sign-in happens inside Iris and goes to Apple. To do it, Iris uses "anisette" data, the machine identifiers Apple asks for. The app contains the address of a public anisette server (`ani.sidestore.io`), so some setups may use it. Someone who doesn't want their main Apple ID involved can use a second free one.

## How the phone releases on publik are built

`Blueturboguy07/kneecap` (MIT) runs `xcodebuild` for `generic/platform=iOS` with signing off, zips `Payload/App.app`, and attaches it with `gh release create` as `kneecap-1.0.11.ipa`. Lunara (AGPL-3.0) names its file the same way. `scripts/make-ipa.sh` does the equivalent for Swath. No code was copied from either.

## Tested and not tested

- Tested: Iris's own unpack, bundle ID and part-listing code accepts `Swath-1.0.0.ipa` (run from the Windows installer's `agent.py`, without signing or a phone).
- Not tested: a full install, Apple's sign-in, or renewal. Those need a phone, a cable and someone's Apple ID.
