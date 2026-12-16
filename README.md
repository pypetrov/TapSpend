# TapSpend

## Installing on your iPhone (development)

With the iPhone connected over USB, unlocked and trusted, and xtool 1.24.0 logged in (`xtool auth login`, typed at xtool's own prompt):

```
scripts/install-on-iphone.sh                # latest CI build (needs the GitHub CLI)
scripts/install-on-iphone.sh --ipa FILE     # local IPA with its FILE.sha256 beside it
scripts/install-on-iphone.sh --dry-run      # run every check, install nothing
```

The script never accepts an Apple ID or password as an argument. Its checks and tests: `scripts/tests/install-on-iphone.test.sh`.
