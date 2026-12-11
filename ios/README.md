# Crumble for iOS

Chat with your bots and view their automations on iPhone and iPad. Configure the server in Crumble on the web. The iOS and macOS apps use [apfelkern](../apfelkern/README.md) to communicate with the server.

## Requirements

- iOS / iPadOS 26+ and Xcode 26+.
- A running Crumble server from the sibling `bot` repository.

## Run and connect

1. Open `Crumble.xcodeproj` in Xcode and run the **Crumble** scheme on a simulator or signed device.
2. In **Settings**, enter your server's HTTPS address in **Server URL**. For a local server listening on port `7337`, use `http://127.0.0.1:7337` from Simulator.
3. Tap **Sign in with Authentik** and complete sign-in in the browser.

For development overrides, set `CRUMBLE_URL` and `CRUMBLE_TOKEN` in the scheme's environment variables.

## Build and test

```sh
./scripts/build.sh        # Unsigned build of app and test targets (runs in CI)
./scripts/test.sh         # Run unit and UI tests on an available iPhone simulator
./scripts/test.sh unit    # Unit tests only
./scripts/test.sh ui      # UI tests only
swiftlint lint            # Lint Swift sources
./scripts/release.sh      # Archive and upload to TestFlight; see ../README.md#releases
```

## Push notifications

Without APNs configuration, the app posts local notifications while connected to `/v1/events`. For remote APNs delivery while suspended or terminated, sign the `ng.crumbli.ios` App ID with Push Notifications enabled and configure `CRUMBLE_APNS_*` on the server (see `bot/docs/native-push.md`).

A reply that waits for the owner plays the web's approval or credential cue. A remote push uses the system sound until the app is open, because the server sets that sound in the APNs payload.
