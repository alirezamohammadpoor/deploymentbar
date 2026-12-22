# Deploymentbar

A native macOS menu bar app (macOS 14+) for monitoring Vercel deployments. The app is called Deploymentbar; the Xcode project, scheme and targets are still named `VercelBar`.

## Commands

```bash
# Build
xcodebuild -project VercelBar.xcodeproj -scheme VercelBar -configuration Debug build

# Tests
xcodebuild -project VercelBar.xcodeproj -scheme VercelBar -configuration Debug test

# After editing project.yml or adding files (XcodeGen)
./scripts/dev/regenerate-project.sh

# Landing page
cd web && bun run dev
```

If the build fails with "resource fork, Finder information, or similar detritus not allowed", run `xattr -cr App Core Features Resources VercelBar.xcodeproj` and delete `~/Library/Developer/Xcode/DerivedData/VercelBar-*`.

## Layout

- `App/`: lifecycle, Sparkle updates, screenshot harness
- `Core/API/`: Vercel and GitHub client and models
- `Core/Services/`: stores, refresh engine, notifications, credentials, single-instance lock
- `Features/`: StatusBar (popover), Settings, Onboarding, Logs, Auth
- `project.yml` is the source for the Xcode project and `App/Info.plist`. Change versions and plist keys there.

## How it works

- **Auth is a personal access token**, not OAuth. `AuthSession` validates it and `CredentialStore` keeps it in the Keychain, along with an optional GitHub token for CI check status. Token pages are in `VercelEndpoints.swift`.
- **`RefreshEngine`** polls on the interval from settings, and faster while a build is active or queued. Errors back off exponentially. An unauthorized response signs the user out and clears the token.
- **UI** is SwiftUI inside AppKit controllers, styled with the Naqsh design system. Naqsh is a local package at `../naqsh`, so that repo must sit next to this one.
- Dependencies: Sparkle (updates) and Naqsh.

## Watch out

- Debug builds share the bundle id `com.example.VercelBar` with the installed app, so they use its real Keychain tokens and settings.
- For screenshots, use the DEBUG-only harness in `App/SnapshotHarness.swift` (`DEPLOYMENTBAR_*` environment variables). It uses fixture data and never touches the Keychain.
- The app allows one instance at a time (`/tmp/vercelbar.lock`). The debug log is `/tmp/vercelbar.log`.
- `Config/Secrets.xcconfig` is gitignored. Copy `Secrets.xcconfig.example` and add `SPARKLE_PUBLIC_ED_KEY`.

## Releasing

Bump the version and build number in `project.yml`, regenerate the project, then follow [docs/release-sparkle.md](docs/release-sparkle.md): `preflight.sh`, `archive.sh`, `package.sh` and `notarize.sh` in `scripts/release/`. `notarize.sh` also updates `appcast.xml`, which installed apps read from `main`.
