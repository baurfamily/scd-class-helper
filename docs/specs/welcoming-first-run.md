# Welcoming First-Run Experience

## Goal

Make onboarding feel helpful and welcoming without adding another page to the first-run sequence. The flow should get a new user into something useful quickly, explain optional analytics at the moment the user chooses, and offer role-specific guidance that does not recur unnecessarily.

## Scope

This feature changes the persona page, the end of first-run onboarding, the Public Lists empty-tip treatment, and the My Lists empty state.

It does not change the database-download experience, public-list APIs, list import/export behavior, or the existing help destination.

## First-run sequence

1. Show the existing persona sheet.
2. Add **Welcome to SCD Helper** above the persona choices.
3. Keep the existing Teacher and Dancer explanations and choices.
4. Add a **Share anonymous usage data** toggle below the persona choices.
5. Explain beneath the toggle that:
   - analytics is optional;
   - it is used only for app performance, crash/error diagnosis, and usage analytics;
   - the app does not associate the data with the user's name, account, email, Apple ID, or other direct identity;
   - it can be changed later in Settings > About.
6. Add a **Privacy Policy** link to `https://github.com/baurfamily/scd-class-helper/blob/main/PRIVACY.md`.
7. Continue to the existing How to Use introduction after the role is chosen.
8. Apply the analytics toggle when the user chooses the role and show no separate analytics alert.
9. Keep the How to Use Done action as the final onboarding step.

The analytics toggle defaults off for a new user. It remains optional and can be turned on from the persona sheet rather than requiring another popup. Reopening the persona chooser from Settings must not reset the analytics choice or behave as first-run onboarding.

## Role persistence and landing

- Store the selected Teacher or Dancer role locally so role-specific guidance can be shown later.
- The role choice still controls the existing display defaults and reset behavior.
- On a user's first completed onboarding, land on **Public Lists**.
- On later launches, restore the last selected tab as today.
- Existing users who have already completed onboarding are not moved to Public Lists and are not shown onboarding again.

## One-time Public Lists tip

When a first-time user visits Public Lists after onboarding, show a compact dismissible tip above the search controls.

### Teacher

Show:

> Publish class lists on the Strathspey server? Follow yourself here to have your published lists added to My Lists automatically.

Provide:

- a **Visit Strathspey** link to `https://my.strathspey.org`;
- a **Follow Someone** action that opens the existing subscription flow;
- a dismiss button.

The tip explains that the user can follow their own Strathspey account so future published lists appear automatically.

### Dancer

Show:

> Search for public lists from teachers and events, or use the Dances tab to find individual dances.

Provide:

- a **Search Dances** action that switches to the Dances tab;
- a dismiss button.

Do not prompt dancers to create a Strathspey account or follow themselves.

The tip:

- is shown once per app installation;
- can be dismissed without changing the current tab;
- remains in view while the Public Lists search form is usable;
- does not reappear after dismissal or after it has already been shown on a later Public Lists visit;
- is not shown to existing users who completed onboarding before this feature is introduced.

## My Lists actionable empty state

When My Lists contains no plans, saved lists, or non-dismissed subscribed lists, show the existing empty-state title and a short supporting sentence with two prominent actions:

- **Create a List** opens the existing New List sheet.
- **Find a Public List** switches to the Public Lists tab.

Do not add Import as an action in this empty state. The existing Import from File action remains in the New List sheet.

The existing database readiness state takes precedence while the first database download is active.

## Analytics compatibility

- The consent value continues to use the existing `AnalyticsConsent` storage.
- Selecting the analytics toggle applies consent immediately through the existing analytics startup helper.
- The app does not show the old post-introduction consent alert.
- A user who denies remains unanswered-free and is not prompted again automatically.
- The current Settings > About analytics toggle remains available and authoritative.

## Accessibility and localization

- All new user-facing text uses `LocalizedStringResource`.
- The welcome title, persona controls, analytics explanation, privacy link, tip actions, dismiss controls, and empty-state actions remain usable with VoiceOver and dynamic type.
- Persona and tip content remains scrollable at constrained window sizes.
- The privacy link has an explicit external-link label or system symbol.
- Tips use an announced-but-not-modal presentation and never trap focus.

## Acceptance scenarios

1. A clean first launch displays “Welcome to SCD Helper,” Teacher/Dancer choices, analytics explanation and toggle, and the privacy link on the existing persona sheet.
2. Choosing a role applies the analytics choice and continues to the existing How to Use page without a separate analytics alert.
3. Finishing onboarding opens Public Lists on iPhone/iPad; macOS opens its Public Lists window context according to the platform's existing window model.
4. A teacher sees the teacher-specific follow-self tip once, with the Strathspey link and follow action.
5. A dancer sees the search-oriented tip once, without Strathspey account promotion.
6. Dismissing a tip prevents it from reappearing on relaunch.
7. Empty My Lists offers Create a List and Find a Public List; each button opens or navigates to its intended destination.
8. Existing installations that already completed onboarding keep their last tab and do not receive the new one-time tip.
9. Changing role from Settings updates future role-specific guidance without changing the analytics preference.
