# What is left to publish

1. **Run it in the iPhone simulator.** `scripts/simulator.sh` on a Mac with an iOS runtime, or the Test workflow on GitHub once the repo is public. Fix what it finds, then update the Status note in the README and the pictures in `media/`.
2. **Make `VedSoni-dev/swath` public.** publik lists public repositories only.
3. **Release.** `scripts/make-ipa.sh`, then `gh release create v1.0.0 build/ipa/Swath-1.0.0.ipa build/ipa/SHA256SUMS.txt`.
4. **List it.** Follow https://publikhq.com/skills/publish.md with `manifest.draft.json`. Fill in the file's size and SHA-256. `alternativeTo` needs a square logo file of the paid app; leave the field out to skip that.
5. **Turn on Sign in with publik.** publik holds a listing without it. Get the app token (https://publikhq.com/skills/api.md, step 2), save it as `Swath/Resources/publik-app-token.txt`, raise the version, and release again. The sign-in screen in `Swath/Services/Publik.swift` only appears in builds with that file. It has not been tried, because the token exists only after the listing does.
6. **Install it once with Iris** on a real iPhone, from a Mac and from a Windows PC.
