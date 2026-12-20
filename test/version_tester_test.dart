import 'package:cli_update/cli_update.dart';
import 'package:test/test.dart';

void main() {
  group('VersionTester', () {
    const tester = VersionTester();

    test('detects newer major, minor, patch, and build numbers', () {
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3',
          publishedVersions: const ['1.2.3', '2.0.0'],
        ),
        isTrue,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3',
          publishedVersions: const ['1.2.3', '1.3.0'],
        ),
        isTrue,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3',
          publishedVersions: const ['1.2.3', '1.2.4'],
        ),
        isTrue,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3+1',
          publishedVersions: const ['1.2.3+1', '1.2.3+2'],
        ),
        isTrue,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3',
          publishedVersions: const ['1.2.3', '1.2.3+1'],
        ),
        isTrue,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3+a',
          publishedVersions: const ['1.2.3+a', '1.2.3+b'],
        ),
        isTrue,
      );
    });

    test('returns false when current stable version is equal or newer', () {
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3',
          publishedVersions: const ['1.0.0', '1.2.3'],
        ),
        isFalse,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '2.0.0',
          publishedVersions: const ['1.0.0', '1.9.9'],
        ),
        isFalse,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3+2',
          publishedVersions: const ['1.2.3', '1.2.3+1', '1.2.3+2'],
        ),
        isFalse,
      );
    });

    test('stable version ignores newer published pre-releases', () {
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3',
          publishedVersions: const ['1.0.0', '1.2.3'],
        ),
        isFalse,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '2.0.0',
          publishedVersions: const ['1.0.0', '1.9.9'],
        ),
        isFalse,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3+2',
          publishedVersions: const ['1.2.3', '1.2.3+1', '1.2.3+2'],
        ),
        isFalse,
      );
    });

    test('stable version ignores newer published pre-releases', () {
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3',
          publishedVersions: const ['1.0.0', '1.2.3', '1.3.0-beta.1'],
        ),
        isFalse,
      );
    });

    test('pre-release returns true when a greater version is published', () {
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3-beta1',
          publishedVersions: const ['1.2.3-beta1', '1.3.0'],
        ),
        isTrue,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3-beta1',
          publishedVersions: const ['1.2.3-beta1', '1.2.3'],
        ),
        isTrue,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3-beta1',
          publishedVersions: const ['1.2.3-beta1', '1.2.3-beta2'],
        ),
        isTrue,
      );
    });

    test(
      'pre-release returns false when current version has not been published',
      () {
        expect(
          tester.isUpdateAvailable(
            currentVersion: '2.0.0-dev.1',
            publishedVersions: const ['1.0.0', '1.5.0', '2.0.0-dev.0'],
          ),
          isFalse,
        );
      },
    );

    test(
      'pre-release returns false when published and matches latest pre-release',
      () {
        expect(
          tester.isUpdateAvailable(
            currentVersion: '1.2.3-beta.2',
            publishedVersions: const ['1.0.0', '1.2.3-beta.1', '1.2.3-beta.2'],
          ),
          isFalse,
        );
      },
    );

    test('pre-release returns true when published and differs from latest pre-release', () {
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3-beta.1',
          publishedVersions: const ['1.0.0', '1.2.3-beta.1', '1.2.3-beta.1+1'],
        ),
        isTrue,
      );
    });

    test('pre-release returns true when published and differs from latest pre-release using non-obvious suffixes', () {
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.2.3-beta.1',
          publishedVersions: const ['1.0.0', '1.2.3-beta.1', '1.2.3-beta.1+1'],
        ),
        isTrue,
      );
    });

    test('handles invalid and empty version inputs gracefully', () {
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.0.0',
          publishedVersions: const [],
        ),
        isFalse,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: 'not-a-version',
          publishedVersions: const ['1.0.0', '2.0.0'],
        ),
        isFalse,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.0.0',
          publishedVersions: const ['invalid', '1.0.0', '2.0.0'],
        ),
        isTrue,
      );
    });

    test('handles invalid and empty version inputs gracefully', () {
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.0.0',
          publishedVersions: const [],
        ),
        isFalse,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: 'not-a-version',
          publishedVersions: const ['1.0.0', '2.0.0'],
        ),
        isFalse,
      );
      expect(
        tester.isUpdateAvailable(
          currentVersion: '1.0.0',
          publishedVersions: const ['invalid', '1.0.0', '2.0.0'],
        ),
        isTrue,
      );
    });
    test('latestStableVersion returns highest non-pre-release version', () {
      expect(
        tester.latestStableVersion(const [
          '1.0.0',
          '2.0.0-dev.1',
          '1.3.0',
          '1.2.5',
          'invalid',
        ]),
        '1.3.0',
      );
      expect(
        tester.latestStableVersion(const ['1.0.0-dev.1', '2.0.0-alpha']),
        isNull,
      );
    });
  });
}
