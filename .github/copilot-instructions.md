# Copilot instructions

- Use LocalizedStringResource types to insert text into the UI
- Never edit files via python, sed, awk, perl, or shell redirection. Use the edit/create tools when possible instead of asking the user to interpret scripts to approve.
- Use bash only to run builds and tests (e.g. `xcodebuild -scheme "SCD Class Helper" -destination 'generic/platform=macOS' build`).
