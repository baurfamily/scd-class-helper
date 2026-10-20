# Copilot instructions

- Never edit files via python, sed, awk, perl, or shell redirection. Use the edit/create tools (or Xcode's XcodeWrite/XcodeUpdate) only.
- Use bash only to run builds and tests (e.g. `xcodebuild -scheme MyApp -destination 'generic/platform=macOS' build`).
