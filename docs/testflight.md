# TestFlight

`scripts/testflight.sh` builds the current commit on a Mac and uploads it for internal testers. Those are people with a login to the App Store Connect account, so Apple doesn't review the build first.

A TestFlight build stops working after 90 days, so upload a new one before then.

## Each time
1. Check out the commit to ship, usually the latest `main`.
2. Run `scripts/testflight.sh`. Use `--no-upload` to build, sign and check only.

It needs Xcode signed in to the paid account, `Secrets.xcconfig`, and no uncommitted changes. No Apple key or password is stored in the repo or on GitHub.

## Set up on 29 December 2026
- The paid membership kept the free team's ID, so the app and its bundle ID stayed the same. TestFlight should update an app that was installed from Xcode and keep its data.
- `PULSE_BUNDLE_ID` in `project.yml` sets the iPhone, widget and watch bundle IDs and the App Group. Once a build is uploaded, changing it would make a separate app.
- In App Store Connect, testers are in an internal group under TestFlight.

The app is called Absolutely on the phone and in App Store Connect. The code still calls it Pulse.
