# SCD Class Helper

A SwiftUI app (macOS, iPad, iPhone) for Scottish Country Dance teachers to search dances, plan classes and dance lists, and prepare printable summaries; usable by anyone in the community who would like to lookup dances or track lists, though!

See the [privacy policy](PRIVACY.md) for how SCD Class Helper handles data on iOS and macOS.

## Features

- Search a local copy of the Strathspey Scottish Country Dance Database (dances, crib, formations, intensity, videos, recordings, publications).
- Track the books and collections you own, and see which dances are in them.
- Plan classes and dance lists (dances plus headings, notes, breaks, steps, formations and programme items).
- Attach files to dances; preview supported file types and annotate PDFs with Apple Pencil on iPad.
- Browse public lists from the Strathspey Lists API and save copies.
- Subscribe to a list owner's username to see lists they publish later (existing lists are only added if you choose). Subscribed lists appear in their own tab: a filled bookmark means you saved it, an outline means it arrived through the subscription, and you can remove any that you don't want. Subscriptions check Strathspey when the tab opens (at most every 15 minutes) or on pull to refresh.
- Summaries per list: cribs, diagrams, intensity, and books needed. Each can be shared or printed as a PDF.
- Present focused or list-overview audience displays with per-list appearance
  settings. iPad can use a separate external-display scene while keeping dance
  details on the controller.
- Match recordings to Apple Music and play them in the app.
- Dance types are color coded: green jigs, red reels/hornpipes, blue strathspeys, purple medleys, orange waltzes/marches.

## Building

Open `SCD Class Helper.xcodeproj` in Xcode and run the `SCD Class Helper` scheme (macOS, iPad or iPhone). Command line:

```sh
xcodebuild -project "SCD Class Helper.xcodeproj" -scheme "SCD Class Helper" -destination 'platform=macOS' build
xcodebuild -project "SCD Class Helper.xcodeproj" -scheme "SCD Class Helper" -destination 'generic/platform=iOS Simulator' build
```

You will need your own signing team, and your own iCloud container and MusicKit capability if you want those features. In debug builds the app does not download from the Strathspey server unless you opt in:

```sh
defaults write net.baurhome.SCDClassHelper allowServerDownload -bool YES
```

### Analytics (optional, opt-in)

Usage analytics only run after the user agrees on first launch (changeable in Settings ▸ About ▸ Privacy). Keys are kept out of source control in a git-ignored `Secrets.xcconfig`:

1. Copy `Secrets.example.xcconfig` to `Secrets.xcconfig` and fill in `NEW_RELIC_TOKEN` (your mobile application token, used by the iOS/visionOS agent) and `OTEL_API_KEY` (a New Relic ingest license key, a different key, used on macOS). `OTEL_ENDPOINT` is optional and defaults to `https://otlp.nr-data.net`.
2. The tracked `SCDClassHelper.xcconfig` optionally includes `Secrets.xcconfig`, so no project configuration is needed. The values reach the app through `SCD-Class-Helper-Info.plist` (`NewRelicToken`, `OTelAPIKey`, `OTelEndpoint`).

The New Relic agent has no macOS build, so on macOS the app exports OpenTelemetry (via the `opentelemetry-swift` SDK, see `Telemetry.swift`) to New Relic's OTLP endpoint instead. Use `Telemetry.shared.event(...)` / `.span(...)` to record custom data. Export activity is logged under the `Telemetry` category in Console.app.

If a key is empty or the file is missing, the app builds and runs without analytics.

For Xcode Cloud, add `NEW_RELIC_TOKEN` and `OTEL_API_KEY` as secret workflow environment variables. `OTEL_ENDPOINT` is optional. The `ci_post_clone.sh` script writes the ignored `Secrets.xcconfig` before Xcode builds and fails clearly if either required secret is missing. Local builds continue to use the existing git-ignored file, so the same archive can include telemetry in either environment.

## Testing

Unit tests (Swift Testing) and UI tests (XCUITest) run from the `SCD Class Helper` scheme. Currently they target iPhone; Mac and iPad have not been covered yet.

```sh
xcodebuild -project "SCD Class Helper.xcodeproj" -scheme "SCD Class Helper" \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -parallel-testing-enabled NO test
```

Use `-only-testing:"SCD Class HelperTests"` or `-only-testing:"SCD Class Helper UI Tests"` to run one target.

The UI tests launch the app with `-UITesting` (debug builds only). In that mode the app uses a small built-in fixture database and a seeded in-memory personal store, with no network access, no iCloud and no writes to your real data. The fixture lives in `SCD Class Helper/TestSupport.swift` and is also used by the unit tests.

## Other sites and services

This app is a client of community-run resources. Please be considerate of them; the app caches aggressively to keep requests low.

| Service | What is fetched | When |
|---|---|---|
| `media.strathspey.org/scddata/scddata-2.0.sql` | The Strathspey database dump, converted to a local SQLite file. | On first run, and on update checks. Skipped if a recent shared snapshot is available (see iCloud). |
| `my.strathspey.org/dd/api/lists/v1/list` | Public dance lists ([Lists API docs](https://my.strathspey.org/docs/db/lists-api/)). | When you search or open public lists. |
| `my.strathspey.org/dd/diagram/kr/{id}` | Dance diagram PNG images. | When you view a diagram. Cached on disk for 30 days. |
| YouTube / Vimeo | Video links from the database open in an in-app web view. | Only when you open a video. |
| Apple Music (MusicKit) | Catalog search and playback for recordings. | Only after you grant Music access. |

Diagrams are not in the database dump, so they are loaded on demand from Strathspey and are not redistributed by this project.

## Data stored and iCloud

The app keeps two kinds of data in two different places:

- **The dance database is shared and read-only.** It is a single SQLite file built from the Strathspey dump. Devices download that one file (from the shared public CloudKit database, or from Strathspey if no snapshot is available) and search it locally. The dances are not stored as individual CloudKit records.
- **Your own data is personal and private.** Class plans, notes, lists and so on are stored as records in a CloudKit schema in your private iCloud account, synced between your devices.

**On device (never leaves it):**

- The local dance database (a SQLite file) and downloaded dump (`Library/Caches/SCDClassHelper`).
- Cached diagram images (cache directory).
- Presentation appearance defaults and per-list presentation configuration,
  plus optional resized presentation background images.
- Settings and preferences.

**Synced via your private iCloud (CloudKit, SwiftData), if you are signed in:**

- Class plans and their items.
- Teaching notes for individual dances.
- Saved lists (including a copy of the list data).
- Subscriptions (the usernames you follow) and the summaries of lists they published, including ones you removed so they don't return.
- Owned publications and book collections.
- Dance attachments and PDF page markups.

This data is stored in your private CloudKit database; the developer cannot see it. Without iCloud it stays on the device only.

**Public CloudKit database (read-only to the app):** a pre-built copy of the dance database ("shared snapshot") so new installs do not each download from Strathspey. Each snapshot is one `DatabaseSnapshot` record (`version`, `danceCount`, and the SQLite file as an asset), not a record per dance. The app only reads it, and sends no personal data. The schema is in `CloudKit/schema.ckdb`, and `Scripts/publish-snapshot.sh` is the maintainer's tool for publishing snapshots.

```bash
./Scripts/publish-snapshot.sh
```

With no arguments, this downloads the latest Strathspey dump, validates the
SQLite snapshot, publishes it to the public production CloudKit database, and
retains the newest version plus one previous version for rollback. The script
discovers the team and container IDs from the Xcode project. Pass
`development` to publish to that environment, or pass a local dump path for
troubleshooting.

This needs both CloudKit token types from
<https://icloud.developer.apple.com>. Save the short-lived data-operation user
token with `xcrun cktool save-token --type user`, and the schema management
token with `xcrun cktool save-token --type management`. `cktool` ships with
Xcode, so `xcode-select` must point at Xcode (or set `DEVELOPER_DIR`). The
script deploys a missing schema automatically in development. Apple's CLI does
not support production schema deployment, so the `DatabaseSnapshot` schema
must be deployed once from CloudKit Console after `CloudKit/schema.ckdb` is
imported into development. The script reports this prerequisite and fails
before publishing if either token is missing or expired.

**Apple Music:** the app uses MusicKit with your permission. It stores no Apple Music account data.

There are no ads or accounts. Anonymous usage, performance and crash data is sent to New Relic only if you agree to it on first launch (you can change this in Settings ▸ About), and no other data is sent to anyone other than the services listed above.

## Acknowledgements

- **[The Strathspey Server / Scottish Country Dance Database](https://my.strathspey.org/)** and its volunteers, for the dance data, lists API and video/recording information. This project is unofficial and not affiliated with or endorsed by them.
- The **Royal Scottish Country Dance Society (RSCDS)**, whose dance and teaching traditions this app supports. Not affiliated.
- Dance cribs, diagrams and data remain the property of their respective authors and publishers.

## License

This work is published under the MIT license. In a nutshell, you are welcome to use or copy this code, but please credit me.
