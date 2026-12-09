# Present Class List Overview

> This specification is supplemented by
> [Unified List Presentation and iPad External Display](unified-list-presentation-and-ipad-external-display.md).
> **Present Overview** is now the **List View** layout selected from the unified
> **Present** configuration flow rather than a separate primary action.

## Goal

Add a second audience-facing presentation mode for an open class or programme
list. Unlike the existing focused presentation, **Present Overview** keeps a
short, flat section of the list visible at once so attendees can see roughly
where the class is in the programme without one item visually dominating the
screen.

## Naming

- Name the new mode **Present Overview**.
- Retain **Present List** as the name of the existing focused presentation.
- Refer to the feature generically as the list overview only in maintainer-facing
  implementation names; all user-facing labels use the localized product names
  above.

## Platforms and entry points

### iPhone and iPad

- Add a localized **Present Overview** action next to the existing **Present
  List** action in the list's **Summaries** section.
- Opening **Present Overview** presents the overview full-screen and selects the
  first list item when the list has no current selection.
- The full-screen view does not show persistent app controls over the audience
  presentation.
- Tapping the presentation reveals a localized **Done** button temporarily,
  then hides it again after a short inactivity period.
- Tapping a visible row both selects that row and reveals **Done**.
- Pressing Escape on an attached keyboard dismisses immediately, even while the
  **Done** button is hidden.
- Dismissal returns to the normal list at the newly selected item.
- The view is suitable for AirPlay or wired screen mirroring.

### macOS

- Add a separate audience window named **Present Overview**.
- Provide a matching Window-menu command to show or reuse that window.
- Opening the overview from a controlling list window uses that list and its
  selected item.
- Closing, moving, resizing, or full-screening the overview does not close the
  controlling list window.
- At most one overview window can exist.
- The existing focused **List Display** window and the overview window are
  distinct display modes. Opening one must not silently replace or rename the
  other window.

## Visual layout

- Show the list name in a restrained header above the programme rows.
- Choose the visible item count from the configured row size and available screen
  geometry rather than requiring an exact count.
- The default **Standard** size targets roughly four to five rows on common
  display sizes.
- Keep as much list context visible as remains readable; a compact size may
  show more rows, while a large size may show fewer.
- Give every visible item the same row height, text hierarchy, horizontal
  alignment, corner treatment, and available width.
- A selected item's importance comes from a clear border, opaque fill, and
  localized accessibility state rather than from becoming larger than adjacent
  rows.
- Center the selected item in the viewport when the visible-row count and list
  contents permit.
- Near the beginning or end of a list, shift the visible window rather than
  replacing valid list items with empty placeholder rows.
- If the list itself has fewer items than can fit, show all available items.
- Show the same settled row count unless the viewport size or configured row
  size changes; clipping from a transition may be visible while an animated
  change is in progress.
- Maintain generous spacing between the list header and rows, and between rows,
  while keeping all visible items comfortably readable at TV or projector
  distance.
- Use a compact list-like row rather than the existing presentation's large
  billboard panels.
- Dance-type accent bands are wide enough to remain obvious at presentation
  distance, approximately twice the original overview band width.
- Accent bands fill the tile vertically and sit flush against its left edge.
- The selected List View tile uses the configured tile opacity; other tiles use
  the Secondary Tile Opacity. Selection is also distinguished by its border and
  text weight.
- A heading acts as a page break and is not shown as a tile. The visible page
  contains only the items between the surrounding headings; selecting the
  heading itself shows the following page with no tile selected.
- The header reads "List Name: Current Heading" when a heading applies to the
  page, and just the list name otherwise. It is a thin edge-to-edge header
  backed by the configured tile color, tile opacity, and font color.
- In landscape, use the horizontal space by placing the dance's compact summary
  in a trailing, right-aligned block inside the same tile. Limit that summary to
  the existing short format code—such as **J32 3/4L**—so it occupies a
  near-square area without compromising title size.

## Appearance settings

Add an **Overview Presentation** area under Settings > Display.

It provides:

- **Row Size** with Compact, Standard, Large, and Extra Large choices.
- **Background Color** using the system color picker.
- **Font Color** using the system color picker.
- An optional **Background Image** with Choose and Remove actions.

Behavior:

- Standard is the default row size and targets roughly four to five visible
  items on common iPhone, iPad, and TV/projector geometry.
- Compact is intended for a denser programme overview, and Large and Extra Large favor
  distant readability. Row Size changes preferred tile height in both directions as
  well as the maximum number of visible rows.
- Background and font colors apply to **Present Overview** rather than changing
  the normal list or the existing focused **Present List** presentation.
- The selected background color displays beneath the image and is also used
  when no image is configured.
- The background image is scaled to fill without distortion and cropped
  according to the display aspect ratio.
- A configurable contrast scrim is not required; use a fixed darkening layer
  behind text when an image is present.
- Save every explicitly chosen font and background color. Do not reject colors
  based on a hidden contrast heuristic.
- Provide a 10–100% image-opacity control. The default is 65%, with a light
  fixed scrim; this keeps the image visible while allowing presentation rows to
  remain legible.
- Background and font controls affect the whole overview consistently: list
  heading, primary text, and secondary metadata remain related through opacity
  and weight rather than using unrelated colors.
- Dance-type accents and selected-row borders remain visible against custom
  colors; a selected row must not rely on color alone.
- Appearance choices are app-level defaults shared by local and public lists.
  They are not synced through iCloud.
- The optional background image is stored locally, bounded and resized for
  audience-display use, and never included in list sharing or export.
- An image import failure is explicit and leaves the previous appearance intact.

Changing a setting applies the next time the overview is opened. The controlling
teacher does not need audience-display controls floating over the presentation.

## Item content

Each row has the same density and supports all list item types:

- dances;
- extras and alternatives;
- headings;
- notes;
- step practice;
- formation practice;
- programme, break, and other text items.

For a dance:

- The name is the primary text.
- Supporting text includes the full type, bars, set notation/formation, and
  couples when those values are available.
- Dance-type color is used as an accent and never as the only indication of
  type.
- Extra and Alternative state uses the same symbol treatment as the normal
  list and is included in the accessible label.

For a non-dance item:

- The item title is the primary text.
- Its useful category or activity marker is secondary.
- A heading displays its title without an additional **Heading** label and uses
  slightly lighter type so it reads as a separator rather than a dance.

Unknown metadata is omitted cleanly. Titles wrap rather than being truncated.
Long metadata may wrap or use a responsive compact presentation before changing
row equality.
- In landscape, neighboring dance titles reduce to one line before wrapping;
  focused-view titles continue to use the focused layout's own sizing.

## Selection and interaction

### iPhone and iPad

- Tapping any visible row selects that item.
- Tapping anywhere also reveals the temporary dismissal control described in
  the iPhone and iPad user flow.
- Swiping vertically one row at a time moves selection to the previous or next
  item:
  - swipe up advances;
  - swipe down moves back.
- Swiping follows the finger for visible feedback, then settles to one item.
- With a hardware keyboard, Left Arrow and Up Arrow select the previous item,
  while Right Arrow and Down Arrow select the next item.
- Selection does not wrap at either end of the list.
- A swipe at the beginning or end settles back without changing selection.
- An attached keyboard's Escape key dismisses the full-screen presentation.
- Interaction targets remain distinct from scrolling: the visible programme
  window moves as selection changes rather than exposing a conventional
  scrollable document.

### macOS

- Clicking any visible row selects that item.
- Vertical trackpad or mouse-wheel gestures advance one item per deliberate
  gesture, using the same no-wrap boundary behavior as iOS.
- Left Arrow, Right Arrow, Arrow Up, and Arrow Down offer equivalent keyboard
  navigation.
- Escape, Done, or closing the window has the platform-standard dismissal
  behavior.

### Synchronization

- Selection changes in either the overview or the normal controlling list update
  the other immediately.
- Reordering, adding, deleting, editing, or enriching list items refreshes the
  overview without changing item identity.
- Duplicate occurrences of a dance remain distinct by list-item identity.
- Opening another list updates the list name, item order, and selection.
- If the selected item is removed, select the nearest remaining item rather than
  showing stale content.
- Clearing the active list or otherwise losing a valid list snapshot shows a
  neutral blank presentation.

## Accessibility and localization

- All new user-facing strings use `LocalizedStringResource`.
- Rows expose a concise combined accessible label containing the category,
  title, and available supporting metadata.
- Selection is conveyed by accessibility state and visual treatment, not color
  alone.
- Selection changes receive a concise announcement without rereading the whole
  overview.
- VoiceOver users can select visible rows and invoke previous/next actions
  without requiring a gesture.
- The equal row sizing and configured density must adapt to Dynamic Type. If
  the requested density cannot remain readable at the largest accessibility
  sizes, show fewer rows rather than truncate titles or compress tap targets.
- Preserve readable structure through row backing, weight, borders, and the
  image scrim when the selected colors permit; user color choices are not
  silently overridden.

## Data and privacy

- Reuse `ListDisplayItem`, the active list snapshot, and the same selection
  identity used by the existing presentation.
- Do not create a second list-data copy or perform another network request.
- Keep activation state and the chosen presentation mode local; do not sync
  them through iCloud.
- Expose only the public-facing list summary already used by the existing
  presentation.
- Do not display teaching notes, cribs, attachments, recordings, diagrams, or
  other private detail content.
- Do not include list names, item names, or other presentation content in
  telemetry.

## Acceptance scenarios

1. **Present Overview** appears beside **Present List** for a non-empty local,
   saved public, or subscribed list.
2. iPhone and iPad open the overview as a full-screen presentation; macOS opens
   one reusable overview window.
3. The Standard row size shows several similarly sized rows, normally four or
   five on common display sizes, without enforcing an exact count.
4. Compact and Large settings visibly change row size and therefore may change
    the number of visible rows.
5. The selected item is centered when the list and viewport permit; at list
    boundaries the window shifts to retain as many valid rows as possible.
6. All rows retain equal dimensions, alignment, and text hierarchy; only
   selection treatment distinguishes the current row.
7. Tapping or clicking a visible row changes the controlling list's selected
   item.
8. Vertical swipe, wheel, and keyboard actions move one item without wrapping.
9. Normal list selection changes update the overview immediately.
10. Dances and non-dance programme items use the same row treatment and show
   useful type information.
11. Repeated dances remain separate by list-item identity.
12. Long names remain readable and the overview adapts to Dynamic Type rather
    than truncating titles.
13. Dismissing the iOS presentation returns to the normal list at the latest
    selection.
14. Closing the macOS overview leaves the controlling list usable and reopening
    restores the active list snapshot rather than creating duplicate windows.
15. Row size, background color, font color, and an optional image persist as
    local overview defaults and are applied consistently without being shared.
16. Every selected color persists, and image opacity controls the image's visual
    prominence without changing the selected colors.
17. The existing focused **Present List** behavior is unchanged.
