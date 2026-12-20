import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:file/file.dart';
import 'package:http/http.dart' as http;
import 'package:io_ext/io_ext.dart';
import 'package:path/path.dart' as p;
import 'package:yaon/yaon.dart';

import 'cli_update_config.dart';
import 'version_tester.dart';

/// Result of checking pub.dev for a newer CLI release.
class const UpdateCheckResult({
  required final String currentVersion,
  required final String packageName,
  required final bool updateAvailable,
}) {}

/// Checks pub.dev (or a custom pub server) for updates to a CLI package,
/// caching the check timestamp in `<profileDir>/.<packageName>.yaml`.
class const UpdateChecker({
  final String? cacheFileName,
  required final String currentVersion,
  final Map<String, String>? environment,

  /// The frequency with which to check. Checks will not be performed more
  /// frequently than this duration.
  final Duration frequency = const Duration(hours: 1),
  final http.Client? httpClient,
  final DateTime Function()? now,
  required final String packageName,
  final String? profileDir,
  final String pubTokenName = defaultPubTokenName,
  final String? publishTo,
  final VersionTester versionTester = const VersionTester(),
}) {
  /// Creates an [UpdateChecker] from a parsed or `embed`-generated pubspec map.
  factory fromPubspec(
    Map<String, Object?> pubspec, {
    String? cacheFileName,
    Map<String, String>? environment,
    Duration? frequency,
    http.Client? httpClient,
    DateTime Function()? now,
    String? profileDir,
    String? pubTokenName,
    String? publishTo,
    VersionTester versionTester = const VersionTester(),
  }) {
    final name = pubspec['name']?.toString().trim();
    if (name == null || name.isEmpty) {
      throw ArgumentError.value(
        pubspec,
        'pubspec',
        'Missing non-empty "name" entry.',
      );
    }

    final version = pubspec['version']?.toString().trim();
    if (version == null || version.isEmpty) {
      throw ArgumentError.value(
        pubspec,
        'pubspec',
        'Missing non-empty "version" entry.',
      );
    }

    CliUpdateConfig? config;
    final rawConfig = pubspec['cli_update'];
    if (rawConfig is Map) {
      try {
        config = CliUpdateConfig.fromJson(Map<String, dynamic>.from(rawConfig));
      } catch (_) {
        config = null;
      }
    }

    final resolvedPublishTo = publishTo ?? pubspec['publish_to']?.toString();

    return UpdateChecker(
      cacheFileName: cacheFileName ?? config?.cacheFileName,
      currentVersion: version,
      environment: environment,
      frequency: frequency ?? config?.frequency ?? const Duration(hours: 1),
      httpClient: httpClient,
      now: now,
      packageName: name,
      profileDir: profileDir,
      pubTokenName: pubTokenName ?? config?.pubTokenName ?? defaultPubTokenName,
      publishTo: resolvedPublishTo?.trim(),
      versionTester: versionTester,
    );
  }

  static const checkedVersionKey = 'checked_version';
  static const defaultBaseUrl = 'https://pub.dev';
  static const defaultPubTokenName = 'PUB_TOKEN';
  static const lastUpdateCheckKey = 'last_update_check';
  static const pubPackagesPath = '/api/packages/';
  static const updateAvailableKey = 'update_available';

  /// Fetches published version strings for [packageName] from [baseUrl]
  /// (defaulting to [defaultBaseUrl]), authenticating with a Bearer token from
  /// `environment[pubTokenName]` when present.
  static Future<List<String>> fetchVersions({
    String? baseUrl,
    Map<String, String>? environment,
    http.Client? httpClient,
    required String packageName,
    String pubTokenName = defaultPubTokenName,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final env = environment ?? Platform.environment;
    final token = env[pubTokenName]?.trim();
    http.Client? ownedClient;
    final http.Client client;
    if (httpClient != null) {
      client = httpClient;
    } else if (token != null && token.isNotEmpty) {
      ownedClient = _TokenHttpClient(token: token);
      client = ownedClient;
    } else {
      ownedClient = http.Client();
      client = ownedClient;
    }

    final resolvedBaseUrl = _resolveBaseUrl(baseUrl) ?? defaultBaseUrl;
    final uri = Uri.parse('$resolvedBaseUrl$pubPackagesPath$packageName');

    try {
      final response = await client.get(uri).timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        return const [];
      }
      return _extractVersions(response.body);
    } catch (_) {
      return const [];
    } finally {
      ownedClient?.close();
    }
  }

  static List<String> _extractVersions(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic> || decoded.isEmpty) {
      return const [];
    }

    final results = <String>[];
    final rawVersions = decoded['versions'];
    if (rawVersions is List) {
      for (final entry in rawVersions) {
        if (entry is Map) {
          final version = entry['version']?.toString().trim();
          if (version != null && version.isNotEmpty) {
            results.add(version);
          }
        }
      }
    }

    if (results.isEmpty) {
      final latest = decoded['latest'];
      if (latest is Map) {
        final version = latest['version']?.toString().trim();
        if (version != null && version.isNotEmpty) {
          results.add(version);
        }
      }
    }

    return results;
  }

  static String? _resolveBaseUrl(String? rawPublishTo) {
    final trimmed = rawPublishTo?.trim();
    if (trimmed == null || trimmed.isEmpty || trimmed == 'none') {
      return null;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return null;
    }
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  Future<UpdateCheckResult> check() async {
    if (publishTo?.trim() == 'none') {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        packageName: packageName,
        updateAvailable: false,
      );
    }

    final currentTime = (now ?? clock.now)().toUtc();
    final cacheFile = _resolveCacheFile();

    if (cacheFile != null && cacheFile.existsSync()) {
      final cached = _readCache(cacheFile);
      if (cached != null &&
          cached.lastCheck != null &&
          cached.checkedVersion == currentVersion &&
          cached.updateAvailable != null &&
          currentTime.difference(cached.lastCheck!) < frequency) {
        return UpdateCheckResult(
          currentVersion: currentVersion,
          packageName: packageName,
          updateAvailable: cached.updateAvailable!,
        );
      }
    }

    try {
      final publishedVersions = await fetchVersions(
        baseUrl: publishTo,
        environment: environment,
        httpClient: httpClient,
        packageName: packageName,
        pubTokenName: pubTokenName,
      );
      if (publishedVersions.isEmpty) {
        return UpdateCheckResult(
          currentVersion: currentVersion,
          packageName: packageName,
          updateAvailable: false,
        );
      }

      final updateAvailable = versionTester.isUpdateAvailable(
        currentVersion: currentVersion,
        publishedVersions: publishedVersions,
      );

      if (cacheFile != null) {
        _writeCache(
          cacheFile: cacheFile,
          lastCheck: currentTime,
          updateAvailable: updateAvailable,
        );
      }

      return UpdateCheckResult(
        currentVersion: currentVersion,
        packageName: packageName,
        updateAvailable: updateAvailable,
      );
    } catch (_) {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        packageName: packageName,
        updateAvailable: false,
      );
    }
  }

  /// Fetches published version strings for this checker's [packageName] using
  /// its configured [publishTo] URL and [pubTokenName].
  Future<List<String>> fetchPublishedVersions() => fetchVersions(
    baseUrl: publishTo,
    environment: environment,
    httpClient: httpClient,
    packageName: packageName,
    pubTokenName: pubTokenName,
  );

  /// Formats the console instructions printed on exit when an update exists.
  String formatUpdateMessage(UpdateCheckResult result) {
    return 'An update for ${result.packageName} is available.\n'
        'To update, run:\n'
        '  dart pub global activate ${result.packageName}';
  }

  String? _defaultProfileDir() {
    final env = environment ?? Platform.environment;
    final home = Platform.isWindows ? env['USERPROFILE'] : env['HOME'];
    if (home != null && home.isNotEmpty) {
      return home;
    }
    return env['HOME'] ?? env['USERPROFILE'];
  }

  _CachedUpdateCheck? _readCache(File cacheFile) {
    try {
      final parsed = yaon.tryParse(cacheFile.readAsStringSync());
      if (parsed is! Map) return null;
      final rawTimestamp = parsed[lastUpdateCheckKey]?.toString();
      final lastCheck = rawTimestamp == null
          ? null
          : DateTime.tryParse(rawTimestamp)?.toUtc();
      final checkedVersion = parsed[checkedVersionKey]?.toString();
      final rawUpdateAvailable = parsed[updateAvailableKey];
      final updateAvailable = rawUpdateAvailable is bool
          ? rawUpdateAvailable
          : null;
      return _CachedUpdateCheck(
        checkedVersion: checkedVersion,
        lastCheck: lastCheck,
        updateAvailable: updateAvailable,
      );
    } catch (_) {
      return null;
    }
  }

  File? _resolveCacheFile() {
    final dir = profileDir ?? _defaultProfileDir();
    if (dir == null || dir.isEmpty) return null;
    final fileName = cacheFileName ?? '.$packageName.yaml';
    return fs.file(p.join(dir, fileName));
  }

  String _upsertYamlScalar({
    required String content,
    required String key,
    required String value,
  }) {
    final linePattern = RegExp(
      '^${RegExp.escape(key)}\\s*:.*\$',
      multiLine: true,
    );
    final replacement = '$key: $value';
    if (linePattern.hasMatch(content)) {
      return content.replaceFirst(linePattern, replacement);
    }
    if (content.isEmpty) {
      return '$replacement\n';
    }
    final separator = content.endsWith('\n') ? '' : '\n';
    return '$content$separator$replacement\n';
  }

  void _writeCache({
    required File cacheFile,
    required DateTime lastCheck,
    required bool updateAvailable,
  }) {
    try {
      cacheFile.parent.createSync(recursive: true);
      var content = cacheFile.existsSync() ? cacheFile.readAsStringSync() : '';
      content = _upsertYamlScalar(
        content: content,
        key: lastUpdateCheckKey,
        value: lastCheck.toUtc().toIso8601String(),
      );
      content = _upsertYamlScalar(
        content: content,
        key: checkedVersionKey,
        value: currentVersion,
      );
      content = _upsertYamlScalar(
        content: content,
        key: updateAvailableKey,
        value: '$updateAvailable',
      );
      cacheFile.writeAsStringSync(content);
    } catch (_) {
      // Ignore cache write errors so startup never fails.
    }
  }
}

class const _CachedUpdateCheck({
  required final String? checkedVersion,
  required final DateTime? lastCheck,
  required final bool? updateAvailable,
});

class _TokenHttpClient({required final String token}) extends http.BaseClient {
  this : _inner = http.Client();

  final http.Client _inner;

  @override
  void close() => _inner.close();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers[HttpHeaders.authorizationHeader] = 'Bearer $token';
    return _inner.send(request);
  }
}
