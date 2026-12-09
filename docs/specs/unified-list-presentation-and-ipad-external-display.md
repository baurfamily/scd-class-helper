# Unified List Presentation and iPad External Display

## Goal

Provide one presentation workflow that can show either the focused
previous/current/upcoming layout or the flatter list overview on the iPad itself,
on a macOS window, or on a separately connected display from an iPad Pro M4.

The unified workflow must let the teacher keep detailed list and dance
information on the iPad while a connected display shows only the audience
presentation.

All platforms use the same presentation configuration and presentation modes.
External Display is an additional destination only for a capable iPad; it does
not replace or specialize the ordinary on-device presentation workflow.

This feature is specifically scoped and supported as an external-display pilot
for the iPad Pro M4. It must use capability detection rather than a hard-coded
hardware identifier: unsupported devices never receive a broken external-display
promise, while compatible later devices may work without a model-list update.

## Replace two presentation actions with one

- Replace **Present List** and **Present Overview** with one localized
  **Present** action in the list's **Summaries** section.
- Keep the existing two layouts and their internal view implementations.
- Tapping **Present** opens a presentation-configuration page rather than
  immediately entering full-screen.
- The configuration page includes:
  - **Focused View** or **List View**.
  - presentation destination.
  - row size, when List View is selected.
  - tile opacity.
  - secondary tile opacity.
  - background and font colors.
  - tile color.
  - a Use Background Image switch, optional background image, and image opacity.
  - a reset-to-app-defaults action.
  - an explicit **Start Presentation** action.
- Start is available only when the selected destination is usable.
- The configuration page is a normal app surface. It must not appear on the
  audience display.

The mode labels are user-facing product terminology:

- **Focused View** means the existing large current-item carousel with previous
  and upcoming context.
- **List View** means the flat, equal-row overview.

This unified launcher is available wherever presentation is currently
available:

- iPhone or iPad without external-display capability presents the selected mode
  full-screen on top of the normal app;
- a capable iPad can choose either full-screen on that iPad or External Display;
- macOS starts the selected mode in a separate presentation window.

The ordinary on-device iPhone/iPad workflow and macOS window workflow are not
contingent on owning an external display.

## Per-list configuration and app defaults

Settings > Display contains the app-level **Presentation Appearance** defaults:

- default mode;
- default row size;
- default background color;
- default font color;
- default optional background image.

Each list stores its own presentation configuration:

- selected mode;
- destination preference;
- row size;
- background color;
- font color;
- optional local background image selection.

Opening a list's presentation configuration uses that list's remembered values.
A list with no saved presentation configuration starts from the app defaults.

Reset-to-app-defaults:

- replaces the list-specific values with the current app defaults;
- persists for that list;
- does not remove or edit the app-level defaults.

Use-this-as-app-defaults, shown next to Reset to App Defaults:

- asks for confirmation, because it overwrites the app-level defaults;
- copies this list's mode, row size, background color, font color, tile color,
  tile opacity, secondary tile opacity, and background image opacity to the
  app-level defaults;
- copies the list's background image to become the app default image when the
  list uses a custom image; when it uses the app default image it is already
  the default, and when it uses no image the app default image is removed;
- does not copy the destination preference, which is not an app default;
- does not change any other list's saved configuration, so lists with their own
  saved configuration keep their values and lists without one pick up the new
  defaults;
- leaves the list's own configuration unchanged apart from an image that was
  custom and is now the app default image.

The list configuration is personal data:

- It is never included in list sharing, public-list publishing, JSON export, or
  CSV export.
- The presentation configuration and image remain local to the device. The
  stable internal list identifier may sync as part of normal list data, but it
  does not carry presentation content.
- A public or subscribed list still owns a local personal presentation
  configuration keyed by its stable list identity.
- Editing or refreshing the public list's content must not reset its local
  presentation configuration.

The initial implementation stores image assets locally and bounded for
presentation use. A future iCloud migration of image assets does not change the
configuration's privacy or export behavior.

## Destinations

The destination picker offers only destinations currently relevant to the
platform:

### iPhone and iPad

- **This Device** presents full-screen on the controlling device for AirPlay
  mirroring or wired mirroring.
- On an iPad with an available external-display scene, **External Display**
  becomes available.
- On iPhone or an iPad without an external-display scene, the configuration
  remains otherwise identical but External Display is omitted. **This Device**
  presents normally.

### macOS

- The only destination is the reusable presentation window.

AirPlay Screen Mirroring remains a valid full-screen fallback. It is distinct
from the iPad external-display scene and must not be described as a
non-interactive dual-screen workflow.

## iPad Pro M4 external-display workflow

### Requirements

- Activate an iPadOS `windowExternalDisplayNonInteractive` scene rather than
  mirroring the controlling iPad screen.
- Register an iOS 27 `UISceneAccessory` from the main controller, keep it
  disabled while presentation is inactive, and enable it only when the user
  starts External Display. This is required for iPadOS to create the
  non-interactive external scene on current OS releases.
- Show only the selected presentation layout on the external display.
- Do not show tabs, navigation, list editing, detail pages, controls, system
  status UI owned by the app, or personal teaching content on the external
  display.
- The external display follows the active list name, ordered audience items, and
  exact selected item identity from the controlling list.
- Selection remains controlled from the iPad. The external scene is explicitly
  non-interactive.
- The iPad remains in the normal app and can show list detail, dance detail,
  cribs, notes, books, attachments, music, or other teacher content.

Official pilot validation is limited to:

- 11-inch iPad Pro with M4;
- 13-inch iPad Pro with M4;
- Stage Manager / extended-display use with a compatible wired external display.

The implementation must not claim supported behavior for iPhone, smaller iPads,
older iPad hardware, or other external-display modes until separately validated.
Capability detection may permit an equivalent later device to use the feature,
but release testing and troubleshooting copy remain M4-focused.

### Opening

1. Connect and configure the external display through iPadOS.
2. Open a non-empty local, saved, or subscribed list on the iPad.
3. Select **Present**.
4. Choose Focused View or List View and adjust this list's appearance if needed.
5. Choose **External Display**.
6. Select **Start Presentation**.
7. The app requests the external-display scene.
8. The iPad remains on the normal list or dance detail; only the external
   display changes to the audience presentation.

If iPadOS cannot immediately activate or place the external scene, show a short
guide explaining the required system setup and let the user retry. Do not
unexpectedly enter full-screen on the iPad as a fallback.

### Selection synchronization

- Selecting a different list item on the iPad updates the external display
  immediately.
- Navigating among dances from the detail pane updates the external display.
- Keyboard arrow navigation updates the external display through the same
  selected-item path as on-device presentation.
- Adding, deleting, reordering, editing, or enriching list items updates the
  external presentation without changing unrelated list identity.
- Duplicate dance occurrences remain distinct by list-item identity.
- A database or network refresh must not clear an otherwise valid audience
  snapshot.
- Opening another list changes the active external snapshot.

### Live configuration changes

While an external presentation is active:

- The list's **Present** action becomes **Presentation Active**.
- Selecting **Presentation Active** reopens configuration.
- Mode and appearance changes apply to the external display immediately after
  each supported change, without stopping the controlling iPad workflow.
- The page includes **Stop Presentation**.
- Stopping the external scene keeps the current list and selected detail open
  on the iPad.
- Starting again reuses the list's persisted configuration.

### Disconnection and failure

- Disconnecting the display does not close, navigate, or clear the iPad's
  current view.
- Treat disconnect as a stopped presentation, with the next start requiring an
  explicit user action.
- Reconnecting must not unexpectedly start the audience view again.
- Activation failure remains on the configuration page with an actionable
  iPadOS setup message.
- A display capability or scene failure never clears list selection or personal
  data.
- If the external display is reconnecting, show no partial, stale audience view
  on the main iPad.

## On-device presentation

The on-device full-screen behavior remains:

- no persistent navigation chrome;
- temporary **Done** after a tap;
- Escape dismissal with a hardware keyboard;
- current selection returned to the normal list on dismissal.
- The iPhone/iPad remains awake while a presentation is active, then restores
  the idle-timer state that existed before presentation.

The configuration page is shown before entering full-screen, rather than
embedding appearance controls in the audience view.

For Focused View, swipe and all four arrow keys continue moving one list item.
For List View, tap and swipe select items and all four arrow keys provide the
same control.

## macOS presentation

- Selecting **Present** opens the same configuration page within the controlling
  list.
- Start opens or reuses one presentation window for the selected mode.
- The list remains fully usable in the controlling window.
- Window selection changes the active list presentation in the same way as the
  existing audience window.
- A live mode change can update the audience window without creating a second
  window.

## Layout and appearance

- Focused View and List View consume the same list-level appearance settings.
- Defaults and per-list overrides use the same persisted representations.
- The audience display applies the chosen background image with a fixed contrast
  scrim, crop-to-fill behavior, and no stretching.
- Color choices always persist. The app does not silently reject a color because
  of a contrast heuristic.
- When an image is present, its opacity can be adjusted from subtle to fully
  opaque. The default is 65% opacity with only a light fixed scrim.
- A presentation based on an app-default image can explicitly turn the image
  off without changing or deleting the app default.
- The image import and resize process is bounded and does not block the rest of
  the app.
- List View retains equal-row sizing and variable visible count.
- Focused View retains the existing large-current-item hierarchy.
- Tile color and tile opacity are independently configurable for the list's
  presentation. The selected
  current/active tile uses the configured opacity; neighboring tiles remain
  proportionally quieter.
- List View uses the configured tile opacity for the selected tile and the
  Secondary Tile Opacity for the others, in addition to a border for selection.
  Focused View uses the Secondary Tile Opacity for neighboring tiles.
- A compact live appearance preview occupies the image-preview position. Row
  size changes the preview's spacing and row heights, so a separate image
  thumbnail and a second preview are not shown.
- The external display uses the actual display geometry rather than the iPad
  screen geometry.

## Accessibility and localization

- All new controls and failure messages use `LocalizedStringResource`.
- Configuration controls remain accessible under VoiceOver and Dynamic Type.
- The external display is non-interactive, but its content keeps meaningful
  accessibility labels for inspection or supported assistive display modes.
- Mode, destination, image status, active state, and stop action never rely on
  color alone.
- On the controlling iPad, starting, stopping, disconnecting, and live mode
  changes receive concise accessibility announcements.
- Background images cannot reduce presentation text below the existing contrast
  target.
- On iPad, image selection uses the system photo picker. The macOS version uses
  a file picker.

## Out of scope

- Direct touch, pointer, or remote control on the external display.
- AirPlay receiver discovery or custom receiver management.
- Automatic placement by pixel coordinates.
- Screen recording or screenshot sharing from within the app.
- Public-list synchronization of per-list presentation settings or images.
- Model-specific behavior for iPads other than the externally validated M4
  pilot.

## Acceptance scenarios

1. A non-empty list shows one **Present** action, not separate Focused/List
   launch actions.
2. **Present** opens a configuration page with mode, destination, appearance,
   reset, and Start controls.
3. A list without personal configuration uses app-level presentation defaults.
4. Presentation mode and overrides persist for that list and do not affect
   another list.
5. Reset-to-app-defaults updates only the current list's presentation settings.
6. List presentation configuration is absent from all share/export formats.
7. On iPhone, iPad without external capability, and macOS, the unified
    configuration retains all ordinary mode and appearance choices.
8. On an iPad Pro M4 with a capable external display connected, External Display
    is an additional available destination and starts an independent scene.
9. The iPad remains on its normal list/dance detail while the external screen
   shows only the audience layout.
10. List and detail selection changes update the external display immediately.
11. The external display never exposes notes, attachments, music controls, or
    other teacher-only detail.
12. Reopening **Presentation Active** changes mode and appearance live.
13. **Stop Presentation** leaves the controlling iPad's current page unchanged.
14. Disconnecting the display stops presentation without navigating or clearing
    the iPad view; reconnecting does not auto-start.
15. Without a compatible external display, iPhone/iPad still presents This
     Device; the page omits the destination picker rather than presenting a
     single-choice control.
16. This Device retains transient-Done and keyboard dismissal behavior.
17. macOS opens one reusable presentation window from the unified configuration.
18. Public/subscribed list refresh preserves local personal presentation
    configuration.
19. VoiceOver, Dynamic Type, localization, and contrast behavior remain usable
    in configuration and presentation views.
20. Leaving a full-screen This Device presentation returns to the list view on
    compact iPhone/iPad layouts; external and window presentations leave the
    controller or separate window unchanged.
