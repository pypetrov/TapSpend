# Setting up a Mac for TapSpend development (future option)

**Not in use.** Development currently happens on the Ubuntu laptop, with iOS builds on GitHub Actions (see `.kiro/steering/workflow.md`). The owner's 2017 Intel MacBook Air (A1466) cannot run Xcode 27, which requires Apple silicon.

If an Apple silicon Mac becomes available, it removes the 15–25 minute CI wait per check. Follow this guide, then update `.kiro/steering/workflow.md` to make the Mac the development machine. Installing on the iPhone stays on the Ubuntu laptop.

## 1. Requirements
- An Apple silicon Mac (M1 or later) running **macOS 26 or later**. `Package.swift` targets macOS 26 for `swift test`, and Xcode 27 needs a current macOS.
- **Xcode 27** from the Mac App Store. Open it once, accept the licence and install the **iOS** platform (the Simulator runtime) when it asks. Together that is about 25 GB.
- Then, in Terminal:
  ```
  sudo xcode-select -s /Applications/Xcode.app
  xcodebuild -version          # expect Xcode 27.x
  xcrun simctl list runtimes   # expect an iOS 26 or newer runtime
  ```
- **Homebrew** (https://brew.sh), then the tools:
  ```
  brew install xcodegen gh
  xcodegen --version           # CI pins 2.49.1; a newer 2.x generates the same project
  gh auth login                # GitHub account pypetrov, for checking CI runs
  ```
- **Kiro**, with this repository opened as the workspace.

## 2. Clone and configure the repository
```
git clone https://github.com/pypetrov/TapSpend.git
cd TapSpend
git config user.name  "pypetrov"
git config user.email "101363335+pypetrov@users.noreply.github.com"
git config core.hooksPath scripts/git-hooks   # blocks pushes with any other email
```
All three settings are repo-local. Never change the global git config: it holds a work email that must never reach this public repository.

## 3. First build and test
```
xcodegen generate --spec project.yml
swift test
UDID="$(scripts/ci/pick-simulator.sh)"
xcodebuild test -project TapSpend.xcodeproj -scheme TapSpend \
  -destination "id=$UDID" -only-testing:TapSpendTests
```
If all three pass, the Mac is ready. `TapSpend.xcodeproj` is generated and git-ignored, so regenerate it after pulling changes to `project.yml` or adding files.

## 4. Continue the work in Kiro
Start a new Kiro session in this folder. The steering files in `.kiro/steering/` load automatically:
- `product.md`: what the app is and the owner's decisions.
- `workflow.md`: how to develop, test, push and install.
- `engineering.md`: coding standards and known pitfalls.
- `status.md`: where things stand and what to do next.

Then ask Kiro to continue the spec tasks in `.kiro/specs/apple-pay-expense-tracker/tasks.md` from the task named in `status.md`.

## Not needed on the Mac
- `install-kit/`, xtool and `scripts/install-on-iphone.sh`. These stay on the Ubuntu laptop.
- `scripts/dev-setup.sh`, `.dev-env/` and the Linux Swift toolchain (swiftly). These are for the Ubuntu laptop only. Xcode already includes Swift.
