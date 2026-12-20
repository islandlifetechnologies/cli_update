import 'package:pub_semver/pub_semver.dart';

/// Determines whether a newer version of a package is available on pub.
class const VersionTester() {
  static int _compareBuild(List<Object> a, List<Object> b) {
    final minLen = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < minLen; i++) {
      final partA = a[i];
      final partB = b[i];
      final int cmp;
      if (partA is int && partB is int) {
        cmp = partA.compareTo(partB);
      } else if (partA is int) {
        cmp = -1;
      } else if (partB is int) {
        cmp = 1;
      } else {
        cmp = partA.toString().compareTo(partB.toString());
      }
      if (cmp != 0) return cmp;
    }
    return a.length.compareTo(b.length);
  }

  static int _compareVersions(Version a, Version b) {
    final cmp = a.compareTo(b);
    if (cmp != 0) return cmp;
    return _compareBuild(a.build, b.build);
  }

  static bool _isGreater(Version candidate, Version current) =>
      _compareVersions(candidate, current) > 0;

  /// Returns `true` if [publishedVersions] contains a newer release than
  /// [currentVersion].
  bool isUpdateAvailable({
    required String currentVersion,
    required List<String> publishedVersions,
  }) {
    final Version current;
    try {
      current = Version.parse(currentVersion.trim());
    } on FormatException {
      return false;
    }

    final parsed = <Version>[];
    for (final raw in publishedVersions) {
      try {
        parsed.add(Version.parse(raw.trim()));
      } on FormatException {
        // Ignore invalid version strings from pub responses.
      }
    }
    if (parsed.isEmpty) return false;

    if (!current.isPreRelease) {
      return parsed.any((v) => !v.isPreRelease && _isGreater(v, current));
    }

    if (parsed.any((v) => _isGreater(v, current))) {
      return true;
    }

    final isCurrentPublished =
        publishedVersions.contains(currentVersion.trim()) ||
        parsed.any((v) => _compareVersions(v, current) == 0);
    if (!isCurrentPublished) {
      return false;
    }

    final preReleases = parsed.where((v) => v.isPreRelease).toList()
      ..sort(_compareVersions);
    if (preReleases.isEmpty) {
      return false;
    }

    final latestPreRelease = preReleases.last;
    return currentVersion.trim() != latestPreRelease.toString();
  }

  /// Returns the highest non-pre-release version string from
  /// [publishedVersions], or `null` if no valid stable versions exist.
  String? latestStableVersion(List<String> publishedVersions) {
    Version? bestVersion;
    String? bestRaw;
    for (final raw in publishedVersions) {
      final trimmed = raw.trim();
      final Version parsed;
      try {
        parsed = Version.parse(trimmed);
      } on FormatException {
        continue;
      }
      if (parsed.isPreRelease) continue;
      if (bestVersion == null || _compareVersions(parsed, bestVersion) > 0) {
        bestVersion = parsed;
        bestRaw = trimmed;
      }
    }
    return bestRaw;
  }
}
