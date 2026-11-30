fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## Android

### android listing

```sh
[bundle exec] fastlane android listing
```

Store listing (EN + IT texts, icon, feature graphic, screenshots), no binary

### android release

```sh
[bundle exec] fastlane android release
```

Upload the release AAB to a track (default: internal) with the listing

### android production

```sh
[bundle exec] fastlane android production
```

Promote the internal release to production

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
