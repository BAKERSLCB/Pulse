# TestFlight

`scripts/testflight.sh` builds the current commit on a Mac and uploads it for internal testers. Those are people with a login to the App Store Connect account, so Apple doesn't review the build first.

A TestFlight build stops working after 90 days, so upload a new one before then.

## Each time
1. Check out the commit to ship, usually the latest `main`.
2. Run `scripts/testflight.sh`. Use `--no-upload` to build, sign and check only.

It needs Xcode signed in to the paid account, `Secrets.xcconfig`, and no uncommitted changes. No Apple key or password is stored in the repo or on GitHub.

## Once per app
1. Put the paid team's ID in `DEVELOPMENT_TEAM` in `project.yml`.
2. Run `scripts/testflight.sh --no-upload`. Xcode registers the bundle IDs, App Group and Health access with Apple.
3. In App Store Connect, create the app with that bundle ID. Under TestFlight, make an internal group with automatic distribution and add yourself.

`PULSE_BUNDLE_ID` in `project.yml` sets the iPhone, widget and watch bundle IDs and the App Group. Once a build is uploaded, it can't change without becoming a separate app.

## Moving from a free team
Apple [recommends a new bundle ID and App Group](https://developer.apple.com/forums/thread/855896), because a free team can't release its old ones. The new app installs beside the old one. These stay behind in the old app:
- workouts that haven't synced
- machine photos
- the palette and Apple Health setting

Open the old app and let everything sync before deleting it.
