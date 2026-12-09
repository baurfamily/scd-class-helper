# Privacy Policy for SCD Class Helper

**Effective date:** December 4, 2026

SCD Class Helper is an app for iOS and macOS. This policy explains how the app handles information when you use it.

## Summary

- The app has no accounts, advertising, or cross-app tracking.
- Your personal app content stays on your device and, when iCloud is enabled, in your private iCloud account.
- The developer does not have access to the personal content stored in your private iCloud database.
- Optional analytics is sent to New Relic only after you choose to enable it.
- Some features contact Apple or the community services that provide dance data, lists, diagrams, and videos.
- The app does not sell personal information.

## Information stored by the app

SCD Class Helper stores app content and settings to provide its features. Depending on how you use the app, this can include:

- Class plans and their items, teaching notes, and saved public lists.
- List subscriptions and information about lists you have removed from a subscription.
- Owned publications, book collections, and related preferences.
- Dance attachments, music selections, and PDF annotations.
- Per-list presentation modes and appearance choices, including an optional
  locally stored and resized audience background image. Presentation settings
  and images are not included in shared or exported lists.
- App settings and interface preferences.

This information is stored locally on your device. When iCloud is available and enabled for the app, personal app content is synchronized through Apple's CloudKit service in the user's private iCloud database. Apple processes that data to provide iCloud synchronization under Apple's privacy terms. The developer cannot view it through the app.

The app also downloads and caches a shared, read-only dance database and diagram images on your device. Cached content does not include your personal app content.

## Information sent to provide app features

The app sends network requests only when needed to provide a feature:

- **Apple iCloud/CloudKit:** downloads the public dance-database snapshot and synchronizes your personal app content in your private iCloud database when iCloud is enabled.
- **The Strathspey Server:** downloads the public Scottish Country Dance database, searches and opens public dance lists, and loads dance diagrams. Search terms, list names, owners, and other request details that you submit are sent to that service. Standard connection information, such as your IP address, may be visible to the service.
- **Apple Music and MusicKit:** searches the Apple Music catalog or your music library and provides playback after you grant Apple Music access. The app stores identifiers for selected songs with your personal app content, but it does not receive or store your Apple account password.
- **YouTube and Vimeo:** may receive connection, playback, and device information when you choose to play a video. The Vimeo player is configured with its `dnt=1` parameter.
- **Apple system services:** handles requests to access Apple Music and write an event to Calendar. Calendar event details are passed to Apple's Calendar interface or saved in your selected calendar only when you request that action.

These services operate under their own privacy policies:

- [Apple Privacy Policy](https://www.apple.com/legal/privacy/)
- [The Strathspey Server](https://my.strathspey.org/)
- [YouTube/Google Privacy Policy](https://policies.google.com/privacy)
- [Vimeo Privacy Policy](https://vimeo.com/privacy)

## Optional usage analytics

Analytics is off until you choose to share it in the first-launch prompt or in Settings. You can turn it off at any time in Settings > About. Withdrawing consent takes effect when the app is next launched.

If enabled, the app sends telemetry to New Relic through the New Relic mobile agent on iOS and OpenTelemetry on macOS. The telemetry is used only to analyze app performance, diagnose crashes and errors, and understand usage patterns so the app can be improved. The app does not associate this telemetry with an account, name, email address, Apple ID, or other direct user identity, and the developer does not use it to track users across apps or websites.

Information sent as telemetry can include:

- App version, build, operating system version, device model, and locale.
- Screen and feature-use events, such as a dance search, public-list search, music playback, database update, or data import. Event details contain counts and categories; the app does not include dance notes, attached files, list contents, or search text in custom analytics events.
- Error type, error domain, and numeric error code.
- On iOS, technical identifiers, interaction, diagnostic, and network-performance information collected automatically by the New Relic mobile agent. The agent records technical details needed to diagnose app performance and crashes and may record request URLs. New Relic may use technical identifiers to group events from the same app installation or session, but the app does not deliberately send information that identifies you to the service.
- On macOS, network-request host and path, response status, and timing information for requests instrumented by the app. The app excludes URL query strings from this instrumentation.

New Relic processes this information under its privacy terms. See the [New Relic Privacy Policy](https://newrelic.com/termsandconditions/privacy).

## Sharing and exporting

If you use Share, File Export, or another system sharing interface, the app sends the selected data or file to the destination or service you choose. Sharing is user initiated, and the developer does not receive a copy.

## Retention and control

You control most app data:

- Delete individual plans, notes, lists, subscriptions, publications, collections, attachments, and music selections in the app.
- Delete the app to remove its local data. iCloud data may remain in your iCloud account according to Apple's retention and backup practices.
- Use system settings to manage iCloud, Apple Music, and Calendar permissions.
- Turn optional analytics off in Settings > About. New Relic retains previously submitted telemetry according to its service configuration and policies.
- Remove cached diagram images by clearing the app's data or deleting and reinstalling the app.

## Data security

The app uses operating-system storage and Apple's CloudKit to store personal app content and uses encrypted network connections for its web services. No security system is perfect, but the app is designed to keep personal content out of the developer's systems and out of analytics events.

## Children's privacy

The app is a general-purpose reference and planning tool. It is not directed to children and does not knowingly collect children's personal information for the developer.

## Changes to this policy

This policy may be updated when the app's features or data practices change. The effective date at the top of the policy will be revised, and the updated policy will be available in the app's source repository.

## Contact

SCD Class Helper is published by the `baurfamily` GitHub organization. For privacy questions or requests, open a [repository issue](https://github.com/baurfamily/scd-class-helper/issues/new). Do not include personal app data, account details, or other sensitive information in the public issue; you can instead ask in the issue to continue the request privately.
