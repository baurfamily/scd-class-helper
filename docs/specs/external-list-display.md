# External List Display

> This specification is supplemented by
> [Unified List Presentation and iPad External Display](unified-list-presentation-and-ipad-external-display.md).
> The unified specification changes launch to a single **Present** configuration
> flow and adds an iPad Pro M4 non-mirroring external-display pilot. Existing
> Focused View layout requirements in this document remain applicable.

**Status:** Approved for implementation — 5 December 2026

## Summary

Add an audience-facing presentation for an open list. A teacher uses the app normally while a TV or other screen shows the list's current item, context from the preceding item, and upcoming programme items.

On iPhone or iPad, the presentation can be opened full-screen on the device and then mirrored by AirPlay or a compatible display connection. On macOS, the presentation is a separate window that can be moved or placed full screen.

## Goal

Help people at a class or event know what is currently happening, what comes next, and when the next break or other non-dance activity is approaching, so they can prepare and decide whether to participate.

## Scope

### Initial release

- Follows the list and selected item in the controlling **My Lists** view.
- Supports local lists, saved public lists, and subscribed lists.
- Provides an explicit full-screen iOS/iPadOS presentation for display mirroring.
- Provides a macOS window that can be opened from the Window menu or another consistent app-area window action.
- Displays all selectable list items, including dances, extras, alternatives, headings, notes, step practice, formation practice, and programme/break items.
- Keeps the controlling app completely usable and independent from the audience presentation.
- Works from loaded local/saved list data without requiring another network request.

### Nice-to-have extension

Add one optional previous item above the current item, making the display feel like a vertical carousel: previous context, current item, then upcoming items. The current item remains the dominant item and its baseline sits approximately on the vertical center line of the display. The previous item is visually subordinate, such as reduced size, opacity, or contrast, and is retained only when one exists.

This extension should not compromise the required current/upcoming hierarchy. If space and readability are constrained, the previous item is the first element to omit.

### Out of scope

- Remote control from another device.
- Editing, reordering, or selecting items on the audience display.
- Showing Dance Search, Books, or Public List search on the audience display.
- A standalone browser or shareable presentation.
- Multiple simultaneous audience windows.
- Automatic time-based advancement or scrolling.
- Teacher-only content such as teaching notes, cribs, music, recordings, attachments, diagrams, or internal programme notes unless a future approved requirement explicitly adds it.

## User flow

### iPhone and iPad

1. The teacher opens a list in **My Lists** and selects an item.
2. The teacher selects **Present List** to open the audience layout full-screen.
3. AirPlay or wired screen mirroring shows that full-screen presentation on the external display.
4. Swiping on the controlling device changes the selected item and immediately updates the mirrored presentation.
5. With an attached keyboard, Up/Left select the previous item and Down/Right
   select the next item.

The iOS/iPadOS workflow uses the controlling device as the presentation surface and relies on the system's mirroring behavior.

For both the focused presentation and the overview presentation:

1. Hide the **Done** button when the full-screen presentation first appears.
2. Reveal **Done** temporarily after a tap, then hide it again after a short
   inactivity period.
3. On a visible-row tap, selection and temporary control reveal happen together
   without opening a separate menu.
4. Pressing Escape on an attached keyboard dismisses immediately even when
   **Done** is hidden.
5. VoiceOver can invoke dismissal without depending on the transient visual
   button.

### macOS

1. The teacher opens a list in **My Lists**.
2. The teacher opens the list-display window through the Window menu or a matching app command.
3. The window follows the controlling list window's current list and selected item.
4. The teacher may resize, move, or full-screen the window on a TV or second monitor.
5. Closing the audience window does not close the controlling list window. Opening it again restores or reuses the single presentation window rather than creating duplicates.

### AirPlay screen mirroring fallback

Provide an explicit on-device presentation mode from the list's Summaries section:

1. Add a localized **Present List** action beside Cribs, Diagrams, Intensity, Recordings, and Books Needed in the list's existing **Summaries** section. In the app's Display settings, expose its visibility in a distinct **List Summaries** section and rename the dance-detail page from **Summary** to **Dance Summary** for clarity. The list-presentation setting does not need a sub-view.
2. **Present List** opens the audience layout full-screen on the controlling iPhone or iPad for AirPlay Screen Mirroring or wired preview.
3. The action is available for a non-empty list even when nothing is selected. Opening it selects and presents the first list item.
4. Swipe up advances to the next list item; swipe down returns to the previous item.
5. Each swipe changes the actual selected list item, keeping the current, previous, and upcoming items synchronized.
6. Swiping does not wrap at either end of the list.
7. Hardware Up/Left arrows move to the previous item and Down/Right arrows move
   to the next item without wrapping.
8. A tap reveals the temporary dismissal control; Escape dismisses directly when
   a keyboard is attached.
9. A system dismissal flow returns to the normal list at the newly selected item.

This presentation is intentionally user-invoked. While it is active, the teacher controls it through the vertical carousel rather than the normal list interface.

## Display content

### List identity

Show the list name near the top. It should be easily readable, but clearly less prominent than the current item's name. Do not show list-owner names, app navigation, or list metadata unless later approved.

### Current item

Place the current item prominently in the upper half, with its baseline at approximately the display's center line when using the previous/current/upcoming carousel layout.

For a dance, show:

- Dance name as the largest text.
- Full dance type, such as **Reel**, **Jig**, or **Strathspey**.
- Length in bars when known.
- Set notation/formation when known.
- Number of couples dancing when known.
- A subtle Extra or Alternative marker, preferably using the same symbol treatment already used in list rows. The marker must remain secondary to the dance name and must not be readable only by color.

Unknown fields are omitted without showing `0`, placeholders, or dangling punctuation. If only the name is available, the name remains usable.

For a non-dance item, show that item as the current item using its title and type or activity marker where useful. Examples include a heading, **Break**, **Step Practice**, **Formation Practice**, or programme item. The same hierarchy applies: the item title remains most prominent; its item type is supporting information.

### Previous item

When the nice-to-have behavior is available:

- Show at most one preceding item above the current item.
- Use reduced prominence while retaining comfortable readability.
- Omit it when the current item is first in the list or when its presence would compress the current or upcoming items below their readability threshold.
- For a previous dance, the metadata may be abbreviated; its name must remain understandable.

### Upcoming items

Show the next programme items below the current item in exact list order:

- Show a minimum of two upcoming items whenever at least two remain.
- Prefer three upcoming items when screen geometry and accessible sizing permit.
- Include dances and non-dance items. Breaks and programme activities must remain visible so attendees know what is coming, not only which dances are next.
- Dance rows include at least the full type and bar count when known; set notation and couples follow when space permits and can use a compact representation.
- Non-dance rows use their title and a compact item-type/symbol treatment.
- Extra and Alternative labels use subtle, non-obtrusive symbols consistent with the main list.
- Do not duplicate, reorder, or skip list items when deriving the upcoming sequence.

### End of list

When fewer than three items remain, show only what exists. At the end, leave the upcoming area blank; do not add “No more items” or other placeholder text.

## Selection and synchronization

The audience presentation is derived from the controlling list and the directly selected list item.

- Selecting any selectable item—including a heading, note, step, formation, or programme item—makes it the current audience item.
- The previous and upcoming sequences are calculated around that exact item in the complete list order.
- Selecting an item updates the audience presentation immediately without advancing on a timer.
- Opening another list updates both the list name and item sequence.
- Clearing a valid list/selection shows a neutral blank state rather than stale content.
- Reordering, adding, deleting, or editing items updates the presentation when the active sequence changes.
- Selecting a detail sub-page must not cause an unrelated audience item to replace the controlling list selection.

Duplicate occurrences of the same dance are tracked by list-item identity/order, not merely dance ID, so selecting the second occurrence keeps the correct previous and upcoming context.

## Optional per-list background image

Allow a teacher, while editing a local list, to choose one optional image as the list's presentation background.

- This is a list-level option, not a global theme setting.
- Use a single image per list with a preview and remove action.
- The image is persisted with the list and, if personal data is synced, follows the list's existing personal-data behavior.
- Apply a contrast treatment behind audience text, such as a scrim or blur, so legibility remains guaranteed across light or dark images.
- Place the image as decoration; it must never obscure, replace, or compete with the current item.
- Respect image orientation, aspect ratios, and external-display cropping without stretching the image.
- Do not show the image on the controlling list UI unless the edit workflow or preview explicitly displays it.
- Saved/subscribed public lists may use a locally stored background if the app later makes them editable or allows local presentation overrides. Public-list background synchronization is not part of the first requirement.

Background images must be intentionally bounded for storage and performance. The implementation spec should define supported formats, maximum source dimensions/file size, and whether resizing occurs on import.

### Privacy

A list background is personal audience-presentation data. It must not be uploaded to the public list service or exposed through existing list share/export formats unless separately approved. Other sensitive list details must remain off the audience display.

## Nice-to-have: external-display now-playing information

When the app is actively playing music, the audience presentation may show compact now-playing information so attendees can identify the song and performer.

### Content

- Show the song title and artist when available.
- Show progress through the current track using either a linear progress indicator or a compact circular/radial progress indicator.
- Update the progress without causing the rest of the audience layout to move.
- Omit the block entirely when no music is playing or the app cannot provide trustworthy metadata/progress.
- Never show playback controls, volume controls, queue controls, album artwork, or interactive elements.

This information is always secondary to the current programme item. It must remain smaller, quieter, and visually separate from the current item, previous item, and upcoming sequence.

### Placement

The exact treatment may be selected during visual design, with these preferred candidates:

1. **Compact top strip:** a subtle song-and-artist row directly beneath the list-name header, with a small progress indicator right-aligned. This preserves the current item's central placement and makes the music information easy to isolate.
2. **Current-item companion:** a small right-aligned now-playing block on the same visual row as the current item, using circular progress. This uses space efficiently on wide displays but requires care for long dance and song names.

A fully justified top progress bar is acceptable only if it remains visually quiet and does not read as a media-control surface. A final layout review should test all candidates on a TV aspect ratio, with long titles and artist names, before implementation.

### Settings

This is an app-level presentation preference, not a list property:

- Provide a simple **Show Now Playing on List Display** setting in app Settings.
- Default it to enabled, because the information appears only while music is active and does not add clutter otherwise.
- Do not offer separate switches for title, artist, progress style, or placement.
- Turning it off removes the block from both iOS/iPadOS external displays and the macOS list-display window.

This setting controls appearance only; it must not affect the playback session on the controlling device. The audience display receives no pause, seek, skip, or volume actions.

### Synchronization and privacy

- Follow the app's existing now-playing state rather than creating a second playback system.
- Preserve the presentation if the track metadata or progress is temporarily unavailable; hide the now-playing block rather than showing stale song information as if it were still active.
- Display only public-facing track metadata. Do not expose playlists, queue contents, music-account details, or unrelated device media.
- Song and artist names are audience-facing presentation data but remain excluded from analytics.

### Additional acceptance criteria

- Active app playback produces a compact song/artist display and progress indicator with no controls.
- The current programme item remains the dominant visual element.
- Long song and artist names wrap or truncate safely without moving or compressing the programme hierarchy.
- The progress indicator advances smoothly without frequent VoiceOver announcements.
- Stopping playback removes the block.
- The global setting hides or restores the block consistently across supported platforms.
- The feature adds no interaction or playback authority to the audience display.

**Resolved intent:** This is a desirable nice-to-have, not a requirement for the first usable external-display release. Keep the implementation design-compatible with existing now-playing state so it can be added after the core audience presentation without changing list data or playback behavior.

## Layout and visual hierarchy

- Use a calm, high-contrast layout suitable for a distant TV or projector.
- Reserve a restrained header area for the list name.
- Allocate roughly the upper half to the previous/current context, with the current item still dominant.
- Allocate the lower half to upcoming items in a vertical stack.
- Keep the current item stable near the visual center rather than allowing future-row counts to move it around.
- Use the existing dance-type color convention as an accent, never as the only indication of type.
- Avoid dense metadata, decorative controls, navigation chrome, automatic scrolling, and small footnotes.
- Adapt to landscape TV/projector displays and common external aspect ratios. Portrait layouts retain the same hierarchy with tighter metadata.
- If the optional background is absent, use a clean system background with strong light/dark contrast.
- Present previous, current, and upcoming rows in subtle translucent panels with restrained borders. The focused panel is the full-size reference; immediate previous/next panels are 50% in both dimensions, farther panels shrink toward 25%, and every panel is centered horizontally. Keep the focused-to-neighbor spacing generous, then compact each successive interval based on the neighboring panels' visual heights. The viewport contains enough neighboring rows to fill available space, with edge rows clipped naturally.
- Align previous, current, and upcoming rows to the same leading edge. Dance-type accent bars are only as tall as the row's text block, with no empty extension.
- The full-size focused panel remains visually dominant; surrounding panels are scaled as complete billboards, including their contents.
- A focused item title must never be truncated. It may wrap to as many as three lines, shrink proportionally, or expand its billboard vertically. The focused billboard has an opaque backing, and neighboring rows move outward by the measured expansion so underlying rows never show through or overlap it.

## Accessibility and localization

- All user-facing text uses `LocalizedStringResource`.
- VoiceOver announces a concise item-change update rather than rereading the full presentation whenever a visual layout changes.
- Type, Extra/Alternative status, and item category are conveyed in text or symbols plus accessible labels, never by color alone.
- Dynamic Type remains usable within presentation sizes, with wrapping or a reduced secondary-information density before truncating the item name.
- Background images cannot reduce contrast below the accessibility target.
- Long list names and dance names remain readable through wrapping or responsive type reduction rather than excessive truncation.

## State and data

- The presentation consumes a compact model with list name, ordered displayable item summaries, the selected item identity, and optional background image.
- A loaded list snapshot remains sufficient to show names and available metadata.
- Fuller metadata from the dance database may enrich missing fields without changing item identity or order.
- A database refresh or network failure must not clear an otherwise usable audience presentation or expose internal errors.
- Audience-display activation state is local and is not synced to iCloud.

## Telemetry and privacy

- Do not record list names, item names, owner names, notes, or image content in telemetry.
- Any anonymous event for presentation start/platform must follow the existing opt-in analytics policy.
- The audience display exposes only the list item summary intended for public viewing.
- The optional background is local/personal unless a future feature explicitly makes it shareable.

## Testing expectations

1. **Present List** opens reliably full-screen on the controlling iPhone/iPad and mirrors through the device's display-mirroring configuration.
2. Display disconnection does not disturb the controlling app; the full-screen presentation remains available locally.
3. Selecting every supported item type updates the current item and exact previous/upcoming sequence.
4. At least two upcoming items are visible whenever two remain; three appear when available and readable.
5. Repeated dances in a list track the selected occurrence by item identity, not dance ID.
6. The previous item appears only when valid and is omitted before required current/upcoming readability is compromised.
7. Dances retain full type, bars, set, couples, and subtle Extra/Alternative status where known.
8. Non-dance items display as current and upcoming entries with useful type/symbol information.
9. End-of-list displays no placeholder text or duplicate items.
10. Changing, reordering, adding, deleting, or enriching list items updates the presentation.
11. A background image is optional, removable, persists with a local list, is cropped/contrast-treated safely, and never appears in public list sharing.
12. Missing metadata is omitted cleanly.
13. The macOS audience window moves, full-screens, closes, and cannot duplicate itself.
14. No teaching notes, cribs, recordings, attachments, or other private detail content appears externally.
15. VoiceOver, Dynamic Type, localization, contrast, long titles, and varied display geometry remain usable.
16. The AirPlay mirroring fallback advances and reverses by one complete list item, including non-dance rows, without wrapping.
17. Leaving mirrored presentation returns to the normal list at the newly selected item.
18. A full-screen presentation swipe follows the finger continuously. As rows approach or leave the center, each row's position and scale interpolates smoothly; release snaps the nearest row to focus without the list jumping as a disconnected stack.

## Resolved product decisions

- iPhone/iPad uses an explicit full-screen **Present List** action for mirroring. The app does not claim or require an independently controlled external-display scene.
- Any directly selected list item may be current, including non-dance items.
- The upcoming sequence includes every list item, not only dances.
- Target three upcoming items when space permits, with a minimum of two when at least two remain.
- Display disconnection does not close the on-device presentation; reconnecting resumes whatever the system is currently mirroring.
- Set metadata means the existing compact set notation plus active-couple count.
- Extra/Alternative markers remain subtle and use the current list's iconographic treatment.
- The end of the upcoming sequence is blank rather than showing an end-state message.
- One preceding item is desired as a nice-to-have carousel element, subordinate to the current and upcoming items.
- A per-list presentation background image is desired and belongs in list editing as an optional audience-display enhancement.
- AirPlay Screen Mirroring uses an explicit **Present List** action in the list Summaries section; swiping up selects the next item and swiping down selects the previous item.
- The teacher role enables list presentation by default; the dancer role disables it. A toggle in the Display settings' **List Presentation** section overrides the default in either direction.

## Acceptance criteria

- Mirroring the iPhone/iPad during **Present List** shows the audience presentation externally.
- The active macOS list can open one separate presentation window.
- The audience screen accurately follows the selected list item and complete list order, including breaks and other non-dance items.
- The current item is dominant; one previous item may provide context; at least two subsequent items appear when available.
- Dance metadata and Extra/Alternative markers are readable but visually subordinate to the item name.
- A list can optionally carry a background image that remains legible and private and does not leak through public-list sharing.
- Missing metadata and end-of-list states are handled without placeholders or blank cards.
- All new text is localized, and the presentation supports the app's accessibility and privacy expectations.
