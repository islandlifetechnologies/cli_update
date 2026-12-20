# cli_update

A lightweight Dart package for CLI applications to check `pub.dev` (or a custom pub server) for newer published versions, with local file caching and configurable check frequency.

## Features

- Queries the pub package API (`/api/packages/<package>`) with a 5-second timeout and fails gracefully without disrupting CLI startup.
- Caches check results locally (`<profileDir>/.<packageName>.yaml` by default) so checks only run once per configured `frequency` (defaults to `1 hour`).
- Supports `pubspec.yaml` configuration via `cli_update` (`cache_file_name`, `frequency`, `pub_token_name`) and `UpdateChecker.fromPubspec(...)`.
- Respects `publish_to: none` (skips update checks) and custom `publish_to` pub server URLs.
- Supports authenticated private pub repositories via Bearer token from an environment variable (defaults to `PUB_TOKEN`).
- Compares semantic versions (including pre-release and build metadata) via `VersionTester`.

## Installation

Add `cli_update` to your `pubspec.yaml`:

```yaml
dependencies:
  cli_update: ^1.0.0
```

Or run:

```bash
dart pub add cli_update
```

## Quick Start

```dart
import 'dart:async';
import 'dart:io';

import 'package:cli_update/cli_update.dart';

Future<void> main() async {
  final updateChecker = UpdateChecker(
    packageName: 'my_cli',
    currentVersion: '1.0.0',
  );

  // Run the check in the background so it doesn't block CLI execution.
  UpdateCheckResult? updateResult;
  unawaited(
    updateChecker.check().then((result) => updateResult = result),
  );

  // ... run your CLI command ...

  if (updateResult?.updateAvailable ?? false) {
    stdout.writeln();
    stdout.writeln(updateChecker.formatUpdateMessage(updateResult!));
  }
}
```

When an update is available, `formatUpdateMessage` returns:

```text
An update for my_cli is available.
To update, run:
  dart pub global activate my_cli
```

## Using with `pubspec.yaml` (`UpdateChecker.fromPubspec`)

If you embed or parse your package's `pubspec.yaml` as a `Map<String, Object?>` (for example, using [`embed`](https://pub.dev/packages/embed)), you can construct `UpdateChecker` directly from it:

```dart
final updateChecker = UpdateChecker.fromPubspec(pubspec);
```

`UpdateChecker.fromPubspec` reads:
- `name` (required, non-empty)
- `version` (required, non-empty)
- `publish_to` (optional — `'none'` disables update checks; a valid URL targets that pub server)
- `cli_update` (optional configuration map)

### `pubspec.yaml` Configuration

```yaml
name: my_cli
version: 1.0.0

cli_update:
  frequency: 12h
  cache_file_name: .my_cli_update.yaml
  pub_token_name: MY_CUSTOM_PUB_TOKEN
```

| Key               | Type     | Default                | Description                                                                                          |
| ----------------- | -------- | ---------------------- | ---------------------------------------------------------------------------------------------------- |
| `frequency`       | `string` | `1h`                   | Minimum interval between network checks. Supports `w`, `d`, `h`, `m`, `s`, `ms`, `us` (e.g. `1d12h`). |
| `cache_file_name` | `string` | `.<packageName>.yaml`  | File name used to store the cached check result inside `profileDir`.                                 |
| `pub_token_name`  | `string` | `PUB_TOKEN`            | Environment variable name containing a Bearer token for authenticated pub servers.                   |

## Caching Behavior

By default, `UpdateChecker` writes a YAML cache file to the user's home directory (`HOME` on macOS/Linux, `USERPROFILE` on Windows), or to `profileDir` if provided. The cache records:

- `last_update_check`: UTC ISO-8601 timestamp of the last check
- `checked_version`: the `currentVersion` that was checked
- `update_available`: `true` or `false`

If `checked_version` matches `currentVersion` and less than `frequency` has elapsed since `last_update_check`, `check()` returns the cached `UpdateCheckResult` without making a network request.

## API Overview

- `UpdateChecker`: Performs cached pub update checks and formats update instructions (`check()`, `formatUpdateMessage(...)`, `UpdateChecker.fromPubspec(...)`).
- `UpdateCheckResult`: Holds `packageName`, `currentVersion`, and `updateAvailable`.
- `CliUpdateConfig`: `JsonSerializable` model for the `cli_update` section of `pubspec.yaml`.
- `VersionTester`: Semantic version comparison helper (`isUpdateAvailable(...)`), handling standard releases, pre-releases, and build metadata.

A lightweight Dart package for CLI applications to check `pub.dev` (or a custom pub server) for newer published versions, with local file caching and configurable check frequency.

## Features

- Queries the pub package API (`/api/packages/<package>`) with a 5-second timeout and fails gracefully without disrupting CLI startup.
- Caches check results locally (`<profileDir>/.<packageName>.yaml` by default) so checks only run once per configured `frequency` (defaults to `1 hour`).
- Supports `pubspec.yaml` configuration via `cli_update` (`cache_file_name`, `frequency`, `pub_token_name`) and `UpdateChecker.fromPubspec(...)`.
- Respects `publish_to: none` (skips update checks) and custom `publish_to` pub server URLs.
- Supports authenticated private pub repositories via Bearer token from an environment variable (defaults to `PUB_TOKEN`).
- Compares semantic versions (including pre-release and build metadata) via `VersionTester`.

## Installation

Add `cli_update` to your `pubspec.yaml`:

```yaml
dependencies:
  cli_update: ^1.0.0
```

Or run:

```bash
dart pub add cli_update
```

## Quick Start

```dart
import 'dart:async';
import 'dart:io';

import 'package:cli_update/cli_update.dart';

Future<void> main() async {
  final updateChecker = UpdateChecker(
    packageName: 'my_cli',
    currentVersion: '1.0.0',
  );

  // Run the check in the background so it doesn't block CLI execution.
  UpdateCheckResult? updateResult;
  unawaited(
    updateChecker.check().then((result) => updateResult = result),
  );

  // ... run your CLI command ...

  if (updateResult?.updateAvailable ?? false) {
    stdout.writeln();
    stdout.writeln(updateChecker.formatUpdateMessage(updateResult!));
  }
}
```

When an update is available, `formatUpdateMessage` returns:

```text
An update for my_cli is available.
To update, run:
  dart pub global activate my_cli
```

## Using with `pubspec.yaml` (`UpdateChecker.fromPubspec`)

If you embed or parse your package's `pubspec.yaml` as a `Map<String, Object?>` (for example, using [`embed`](https://pub.dev/packages/embed)), you can construct `UpdateChecker` directly from it:

```dart
final updateChecker = UpdateChecker.fromPubspec(pubspec);
```

`UpdateChecker.fromPubspec` reads:
- `name` (required, non-empty)
- `version` (required, non-empty)
- `publish_to` (optional — `'none'` disables update checks; a valid URL targets that pub server)
- `cli_update` (optional configuration map)

### `pubspec.yaml` Configuration

```yaml
name: my_cli
version: 1.0.0

cli_update:
  frequency: 12h
  cache_file_name: .my_cli_update.yaml
  pub_token_name: MY_CUSTOM_PUB_TOKEN
```

| Key               | Type     | Default                | Description                                                                                          |
| ----------------- | -------- | ---------------------- | ---------------------------------------------------------------------------------------------------- |
| `frequency`       | `string` | `1h`                   | Minimum interval between network checks. Supports `w`, `d`, `h`, `m`, `s`, `ms`, `us` (e.g. `1d12h`). |
| `cache_file_name` | `string` | `.<packageName>.yaml`  | File name used to store the cached check result inside `profileDir`.                                 |
| `pub_token_name`  | `string` | `PUB_TOKEN`            | Environment variable name containing a Bearer token for authenticated pub servers.                   |

## Caching Behavior

By default, `UpdateChecker` writes a YAML cache file to the user's home directory (`HOME` on macOS/Linux, `USERPROFILE` on Windows), or to `profileDir` if provided. The cache records:

- `last_update_check`: UTC ISO-8601 timestamp of the last check
- `checked_version`: the `currentVersion` that was checked
- `update_available`: `true` or `false`

If `checked_version` matches `currentVersion` and less than `frequency` has elapsed since `last_update_check`, `check()` returns the cached `UpdateCheckResult` without making a network request.

## API Overview

- `UpdateChecker`: Performs cached pub update checks and formats update instructions (`check()`, `formatUpdateMessage(...)`, `UpdateChecker.fromPubspec(...)`).
- `UpdateCheckResult`: Holds `packageName`, `currentVersion`, and `updateAvailable`.
- `CliUpdateConfig`: `JsonSerializable` model for the `cli_update` section of `pubspec.yaml`.
- `VersionTester`: Semantic version comparison helper (`isUpdateAvailable(...)`), handling standard releases, pre-releases, and build metadata.
