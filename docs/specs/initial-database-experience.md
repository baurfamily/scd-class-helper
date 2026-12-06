# Initial Database Experience

## Goal

Make the app useful during its first dance-database download while presenting the download as a polished, compact part of the interface rather than replacing the entire application.

The first-launch persona, introduction, and anonymous-usage prompts retain their current order and behavior.

## User experience

### App shell

- Start the database check/download as it does today.
- After the first-launch prompts, show the normal application shell even when the dance database is still unavailable.
- Do not show a full-screen global gate for `checking`, `downloading`, or `importing`.
- Keep the UI non-blocking after an installed database becomes available. The existing "database is updating" behavior for an already usable copy remains unchanged.

### Database readiness view

Use one shared, localized, centered readiness view anywhere the selected content requires the dance database.

While downloading:

- Show a circular progress indicator with a numeric percentage when download progress is measurable.
- Use the indicator without a percentage when progress is not measurable.
- Show the title **Downloading Dance Database**.
- Show smaller supporting text that the first download is approximately 40 MB.
- Explain that the rest of the app remains available while the download continues.

While installing/preparing:

- Keep the same compact circular treatment.
- Show the title **Preparing Dance Database**.
- Explain that the download is complete and the database is being prepared.
- Preserve the last measurable progress behavior appropriate to this phase.

On failure before any database has been usable:

- Show a concise download-error state in place of the progress view.
- Include the failure reason and **Try Again**.
- Keep database-independent areas usable rather than blocking them with the error.

The view must remain visually centered in the space where it is displayed, fit comfortably in a split-view detail column, and avoid a large empty-looking page or a wide linear progress bar.

## Availability by area

### My Lists

The My Lists list, local list data, saved public lists, subscribed lists, and list search remain available during the download.

- Users can create and rename local lists, edit list metadata, add non-dance items, reorder items, import/export, bookmark, subscribe, and duplicate lists.
- A newly created list or existing saved/subscribed list is shown normally.
- A selected dance displays the database readiness view in the dance detail pane until the database is ready.
- Dance-specific list functions such as adding a dance or filling in missing dance metadata wait for the database.
- Opening **Add Dance** while the database is unavailable shows the readiness view instead of an empty result list or error.
- Once ready, dance details load automatically and the dance picker becomes usable without closing or reopening the app.

### Public Lists

Public-list search, list loading, following, bookmarking, subscribing, and duplicating continue to work because those operations come from the network or personal data rather than the local dance database.

A loaded public list displays its items normally. Selecting or opening a dance detail that requires the local database displays the shared readiness view until ready.

### Dances

Dance search depends on the local database and therefore displays the shared readiness view instead of an empty search result or a database-error message.

Once the database is ready, the search options, result count, and search results load automatically.

### Books

Personal collection management remains available while the database downloads. Database-backed book search, book details, and book dance lists display the shared readiness view until they are available.

Once the database is ready, those results populate automatically.

## State and loading behavior

- Database-dependent tasks must be tied to database readiness and rerun automatically when the database becomes ready.
- A failed first query caused by the database not yet existing must not require the user to leave and return to the screen.
- A database update must not replace otherwise usable content once a database has previously been ready.
- Existing locally stored summaries and public-list API summaries remain visible while fuller dance data is unavailable.
- Personal data, public-list data, and network operations must never wait on the dance download unless their selected action genuinely requires the local database.

## Debug reset on next launch

Debug builds include a Database settings toggle named **Reset app on next launch**. It is not included in release builds.

- Turning it on schedules one complete first-run reset for the next app launch.
- The setting can be turned off before relaunching to cancel the scheduled reload.
- The next launch consumes the setting automatically; it remains enabled only until that launch begins.
- The reset clears first-run onboarding, analytics consent, the stored persona, and remembered navigation destinations.
- The forced reload bypasses the normal "already up to date" check and replaces the local shared database with a fresh copy.
- The existing database remains on disk until the replacement is ready to install, so interruption does not remove the last valid copy.
- A failed forced reload continues to use the download-error retry flow, and retrying preserves the forced-reload intent rather than treating the previous local version as current.
- Personal lists, book collections, attachments, teaching notes, music choices, subscriptions, and other user data are preserved.
- The switch is persisted locally and is never synced.

## Localization and accessibility

- All user-facing text uses `LocalizedStringResource`.
- The readiness title, supporting text, progress, and retry state have accessibility labels and announcements appropriate for indeterminate, determinate, completed, and failed states.
- Progress updates do not cause excessive VoiceOver announcements.
- The circular indicator and text retain sufficient contrast and readable dynamic type sizing.

## Acceptance scenarios

1. On a clean launch, the persona, introduction, and usage-data pages appear in their existing order; after them, the app shell is visible during the database download.
2. While downloading, My Lists can create a list and Public Lists can perform a network search.
3. A saved or public list displays its rows during the download; selecting a dance shows the centered readiness view in the dance detail area.
4. The Dances and database-backed Books views show the readiness view rather than an empty state or raw "database not installed" error.
5. Download progress is shown in a circular indicator, including a percentage when available.
6. Preparing/installing uses the same visual component with state-specific text.
7. A failed initial download displays a retry action without preventing list or public-list features from being used.
8. When the first download completes, database-dependent panes and results populate automatically without relaunching.
9. Updating an already installed database continues to leave the existing app content usable.
10. All new text is localized and the UI remains usable with dynamic type and VoiceOver.
