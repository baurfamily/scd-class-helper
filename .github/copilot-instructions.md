# Copilot instructions

- Use LocalizedStringResource types to insert text into the UI
- Never edit files via python, sed, awk, perl, or shell redirection. Use the edit/create tools when possible instead of asking the user to interpret scripts to approve.
- Use bash to run builds and tests (e.g. `xcodebuild -scheme "SCD Class Helper" -destination 'generic/platform=macOS' build`).
- Avoid using bash or a bespoke script when other tools exist to perform the same task
