<p align="center"><img src="Swath/Resources/Assets.xcassets/AppIcon.appiconset/icon.png" width="112" alt="Swath icon"></p>

# Swath

A free iPhone storage cleaner. It finds the copies, retakes, blurry shots and big videos filling your phone, and helps you clear them without losing anything you care about. A free alternative to paid cleaners that charge every week.

<p align="center"><img src="media/02-home.png" width="200" alt="Storage overview"> <img src="media/04-retakes.png" width="200" alt="Retakes with the best shot marked"> <img src="media/08-month.png" width="200" alt="Sorting a month"> <img src="media/09-contacts.png" width="200" alt="Duplicate contacts"></p>

> **Early version.** Swath has not yet been run on a physical iPhone or in the iPhone simulator. The logic tests pass, and it was used by hand in a development build on a Mac with sample files. The publik sign-in was tested up to its real sign-in page, and past it only against a local stand-in. iOS's own permission and delete prompts, iCloud-only photos, large text sizes and big libraries are untested. The screenshots are from that Mac build.

- **Copies.** The same picture saved more than once, even at another size. The largest one stays.
- **Retakes.** Bursts and second tries, with the sharpest shot marked. Tap to change what goes.
- **Blurry photos and screenshots.** Collected in one place. None are picked for you.
- **Videos.** Largest first. Make a smaller copy, see the real new size, then decide.
- **Months.** Go through a month one photo at a time. Swipe right to keep, left to set aside.
- **Contacts.** People you saved twice become one card. The original cards are backed up to Files first.
- **Storage.** What your photos and videos take up, next to everything else.

You always review before anything is removed. iPhone then asks once more, and photos wait in Recently Deleted for up to 30 days.

## Privacy

Your photos, videos and contacts never leave the phone. There is no networking code outside one file, [`Publik.swift`](Swath/Services/Publik.swift). It handles Sign in with publik, which Swath asks for once, the first time you open it. After that it tells publik the app version, a random install ID and that the app is in use, so publik can count users. It never sends anything about your library. Want a build with no networking at all? Delete `Swath/Resources/publik-app-token.txt` before you build, and Swath opens with no sign-in.

## What Swath can't do

iOS keeps apps apart, so no app can clear another app's cache, Safari data, message attachments or System Data. Swath shows you where to do those yourself. It also won't make a phone faster or safer. With iCloud Photos and Optimize iPhone Storage on, you may get back less than the size shown, because the full file may already be off the phone.

## Install

You need an iPhone with iOS 17 or later, a USB cable, and a Mac or Windows PC.

**With Iris**, publik's free install helper, on [Mac or Windows](https://publikhq.com/iris):

1. Install Iris and sign in. On Windows, Iris also sets up Apple Devices from the Microsoft Store.
2. Find [Swath](https://publikhq.com/swath) in Iris and choose to install it on your iPhone. Plug the phone in and tap Trust.
3. Sign in with your Apple ID. A free one works. Iris uses it to sign Swath for your phone.
4. If the phone asks, turn on Developer Mode in Settings, Privacy & Security, and trust your Apple ID in Settings, General, VPN & Device Management.

With a free Apple ID, Apple lets the app run for **7 days**. Install it again from Iris to renew it. Your choices in the app stay. A free Apple ID can have 3 such apps on a phone at a time. More detail: [research/iris-sideloading.md](research/iris-sideloading.md).

**With AltStore or SideStore**, use the `.ipa` from [Releases](https://github.com/VedSoni-dev/swath/releases). It is unsigned on purpose: the tool signs it with your Apple ID.

**With Xcode**, see below.

## Build

```sh
brew install xcodegen
xcodegen generate
open Swath.xcodeproj   # pick your team under Signing & Capabilities, choose your iPhone, press Run
```

| Command | What it does |
|---|---|
| `scripts/test.sh` | Logic tests on this Mac, including Apple's Vision on a sample library |
| `scripts/simulator.sh` | Uses the whole app in a fresh iPhone simulator: iOS prompts, deleting, compressing, merging |
| `scripts/run-mac.sh` | Opens Swath in a phone-sized window on this Mac, on sample files only |
| `scripts/fake-publik.py` | Stands in for publik's sign-in, for testing it without an account |
| `scripts/make-ipa.sh` | Builds the unsigned `.ipa` |

The sample library is made on your Mac from CC0 photos by `scripts/make-fixtures.swift`.

## How it decides

Photos are compared with Apple's Vision feature prints plus a small hash, on 512-pixel versions. Retakes must be within 10 minutes and match at least half of their group, so one long afternoon doesn't become one pile. The best shot is a favorite if there is one, then the sharpest, with faces counting extra. Favorites are never suggested for removal. A photo whose full version is only in iCloud is never called blurry. Contacts merge as "same person" only when they share a number or email *and* the names fit, so two people on one landline stay two people.

## Credits

Swath started from [Sift](https://github.com/ModernAmusements/sift) by ModernAmusements (MIT). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). MIT licensed.
