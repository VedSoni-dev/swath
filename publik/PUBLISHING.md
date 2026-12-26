# Publishing

Live: https://publikhq.com/swath and https://github.com/VedSoni-dev/swath/releases

**To release a new version:** raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml`, run `scripts/test.sh` and `scripts/make-ipa.sh`, then `gh release create vX.Y.Z` with the `.ipa` and `SHA256SUMS.txt`. publik picks up a new release within a day, scans it, and swaps it in.

**Still to do**

1. Run `scripts/simulator.sh` on a Mac with an iOS runtime. It has never run.
2. Install Swath once with Iris on a real iPhone, from a Mac and from a Windows PC, and sign in to publik for real.
3. Then update the "Early version" note in the README, the listing's About text and the pictures in `media/`.
