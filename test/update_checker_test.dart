import 'dart:convert';
import 'dart:io';

import 'package:cli_update/cli_update.dart';
import 'package:file/memory.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:io_ext/io_ext.dart';
import 'package:test/test.dart';
import 'package:yaon/yaon.dart';

MockClient _mockPubClient(List<String> versions, {void Function()? onRequest}) {
  return MockClient((request) async {
    onRequest?.call();
    return http.Response(
      jsonEncode({
        'name': request.url.pathSegments.last,
        'latest': {'version': versions.last},
        'versions': [
          for (final v in versions) {'version': v},
        ],
      }),
      HttpStatus.ok,
    );
  });
}

void main() {
  group('UpdateChecker', () {
    late MemoryFileSystem memFs;

    setUp(() {
      memFs = MemoryFileSystem();
      memFs.directory('/home/user').createSync(recursive: true);
    });

    test('fetches versions, writes cache, and detects update', () async {
      await withFileSystem(memFs, () async {
        var fetchCalls = 0;
        final now = DateTime.utc(2026, 12, 20, 10);
        final checker = UpdateChecker(
          currentVersion: '1.1.0',
          httpClient: _mockPubClient(const [
            '1.0.0',
            '1.1.0',
            '2.0.0',
          ], onRequest: () => fetchCalls++),
          now: () => now,
          packageName: 'run_builder',
          profileDir: '/home/user',
        );

        final result = await checker.check();
        expect(fetchCalls, 1);
        expect(result.updateAvailable, isTrue);
        expect(result.packageName, 'run_builder');

        final cacheFile = memFs.file('/home/user/.run_builder.yaml');
        expect(cacheFile.existsSync(), isTrue);
        final parsed = yaon.parse(cacheFile.readAsStringSync()) as Map;
        expect(parsed[UpdateChecker.lastUpdateCheckKey], now.toIso8601String());
        expect(parsed[UpdateChecker.checkedVersionKey], '1.1.0');
        expect(parsed[UpdateChecker.updateAvailableKey], isTrue);
      });
    });

    test('fromPubspec autofills packageName and currentVersion', () async {
      await withFileSystem(memFs, () async {
        const pubspec = <String, Object>{
          'name': 'my_cli',
          'version': '1.0.0',
          'description': 'Example CLI',
        };
        final checker = UpdateChecker.fromPubspec(
          pubspec,
          httpClient: _mockPubClient(const ['1.0.0', '1.2.0']),
          profileDir: '/home/user',
        );

        final result = await checker.check();
        expect(result.packageName, 'my_cli');
        expect(result.currentVersion, '1.0.0');
        expect(result.updateAvailable, isTrue);
        expect(memFs.file('/home/user/.my_cli.yaml').existsSync(), isTrue);
      });
    });

    test('fromPubspec throws ArgumentError when name or version missing', () {
      expect(
        () => UpdateChecker.fromPubspec(const {'version': '1.0.0'}),
        throwsArgumentError,
      );
      expect(
        () => UpdateChecker.fromPubspec(const {'name': 'my_cli'}),
        throwsArgumentError,
      );
    });

    test('disables update check when publish_to is none in fromPubspec or constructor', () async {
      await withFileSystem(memFs, () async {
        var fetchCalls = 0;
        final client = _mockPubClient(const [
          '2.0.0',
        ], onRequest: () => fetchCalls++);

        final fromPubspecChecker = UpdateChecker.fromPubspec(
          const {'name': 'my_cli', 'version': '1.0.0', 'publish_to': 'none'},
          httpClient: client,
          profileDir: '/home/user',
        );
        final result1 = await fromPubspecChecker.check();
        expect(result1.updateAvailable, isFalse);
        expect(fetchCalls, 0);

        final directChecker = UpdateChecker(
          currentVersion: '1.0.0',
          httpClient: client,
          packageName: 'my_cli',
          profileDir: '/home/user',
          publishTo: 'none',
        );
        final result2 = await directChecker.check();
        expect(result2.updateAvailable, isFalse);
        expect(fetchCalls, 0);
      });
    });

    test(
      'uses publish_to URL as base URL and reads PUB_TOKEN or custom env key',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        final authHeaders = <String?>[];
        final paths = <String>[];
        server.listen((request) async {
          paths.add(request.uri.path);
          authHeaders.add(
            request.headers.value(HttpHeaders.authorizationHeader),
          );
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'name': 'private_cli',
                'latest': {'version': '2.0.0'},
                'versions': [
                  {'version': '1.0.0'},
                  {'version': '2.0.0'},
                ],
              }),
            );
          await request.response.close();
        });

        final baseUrl = 'http://127.0.0.1:${server.port}/';

        await withFileSystem(memFs, () async {
          final defaultTokenChecker = UpdateChecker.fromPubspec(
            {'name': 'private_cli', 'version': '1.0.0', 'publish_to': baseUrl},
            environment: const {'PUB_TOKEN': 'secret-default-token'},
            profileDir: '/home/user',
          );

          final res1 = await defaultTokenChecker.check();
          expect(res1.updateAvailable, isTrue);
          expect(paths.last, '/api/packages/private_cli');
          expect(authHeaders.last, 'Bearer secret-default-token');

          final customTokenChecker = UpdateChecker(
            cacheFileName: '.custom_cache.yaml',
            currentVersion: '1.0.0',
            environment: const {'MY_CUSTOM_TOKEN': 'custom-token-value'},
            packageName: 'private_cli',
            profileDir: '/home/user',
            pubTokenName: 'MY_CUSTOM_TOKEN',
            publishTo: baseUrl,
          );

          final res2 = await customTokenChecker.check();
          expect(res2.updateAvailable, isTrue);
          expect(authHeaders.last, 'Bearer custom-token-value');
        });
      },
    );

    test(
      'fromPubspec reads cli_update config defaults and allows overrides',
      () async {
        await withFileSystem(memFs, () async {
          final firstTime = DateTime.utc(2026, 12, 20, 10);
          var currentTime = firstTime;
          var fetchCalls = 0;

          final pubspec = <String, Object?>{
            'name': 'cfg_cli',
            'version': '1.0.0',
            'cli_update': {
              'cache_file_name': '.cfg_cache.yaml',
              'frequency': '2h',
              'pub_token_name': 'CFG_TOKEN',
            },
          };

          final checker = UpdateChecker.fromPubspec(
            pubspec,
            httpClient: _mockPubClient(const [
              '1.0.0',
              '2.0.0',
            ], onRequest: () => fetchCalls++),
            now: () => currentTime,
            profileDir: '/home/user',
          );

          expect(checker.cacheFileName, '.cfg_cache.yaml');
          expect(checker.frequency, const Duration(hours: 2));
          expect(checker.pubTokenName, 'CFG_TOKEN');

          await checker.check();
          expect(fetchCalls, 1);
          expect(memFs.file('/home/user/.cfg_cache.yaml').existsSync(), isTrue);

          currentTime = firstTime.add(const Duration(minutes: 90));
          await checker.check();
          expect(fetchCalls, 1);

          final overridden = UpdateChecker.fromPubspec(
            pubspec,
            cacheFileName: '.override_cache.yaml',
            frequency: const Duration(minutes: 15),
            pubTokenName: 'OVERRIDE_TOKEN',
          );
          expect(overridden.cacheFileName, '.override_cache.yaml');
          expect(overridden.frequency, const Duration(minutes: 15));
          expect(overridden.pubTokenName, 'OVERRIDE_TOKEN');
        });
      },
    );

    test('uses cached result within 1 hour without HTTP request', () async {
      await withFileSystem(memFs, () async {
        final firstTime = DateTime.utc(2026, 12, 20, 10);
        var currentTime = firstTime;
        var fetchCalls = 0;

        final checker = UpdateChecker(
          currentVersion: '1.1.0',
          httpClient: _mockPubClient(const [
            '1.1.0',
            '2.0.0',
          ], onRequest: () => fetchCalls++),
          now: () => currentTime,
          packageName: 'run_builder',
          profileDir: '/home/user',
        );

        await checker.check();
        expect(fetchCalls, 1);

        currentTime = firstTime.add(const Duration(minutes: 59));
        final cachedResult = await checker.check();
        expect(fetchCalls, 1);
        expect(cachedResult.updateAvailable, isTrue);

        currentTime = firstTime.add(const Duration(hours: 1));
        final refreshedResult = await checker.check();
        expect(fetchCalls, 2);
        expect(refreshedResult.updateAvailable, isTrue);
      });
    });

    test('preserves existing keys in ~/.run_builder.yaml', () async {
      await withFileSystem(memFs, () async {
        final cacheFile = memFs.file('/home/user/.run_builder.yaml');
        cacheFile.writeAsStringSync('theme: dark\nhistory: 10\n');

        final now = DateTime.utc(2026, 12, 20, 10);
        final checker = UpdateChecker(
          currentVersion: '2.0.0',
          httpClient: _mockPubClient(const ['1.0.0', '2.0.0']),
          now: () => now,
          packageName: 'run_builder',
          profileDir: '/home/user',
        );

        final result = await checker.check();
        expect(result.updateAvailable, isFalse);

        final parsed = yaon.parse(cacheFile.readAsStringSync()) as Map;
        expect(parsed['theme'], 'dark');
        expect(parsed['history'], 10);
        expect(parsed[UpdateChecker.lastUpdateCheckKey], now.toIso8601String());
        expect(parsed[UpdateChecker.checkedVersionKey], '2.0.0');
        expect(parsed[UpdateChecker.updateAvailableKey], isFalse);
      });
    });

    test('returns updateAvailable=false on HTTP error', () async {
      await withFileSystem(memFs, () async {
        final checker = UpdateChecker(
          currentVersion: '1.1.0',
          httpClient: MockClient(
            (_) async => http.Response('error', HttpStatus.internalServerError),
          ),
          packageName: 'run_builder',
          profileDir: '/home/user',
        );

        final result = await checker.check();
        expect(result.updateAvailable, isFalse);
      });
    });

    test('formatUpdateMessage includes activation command', () {
      const checker = UpdateChecker(
        currentVersion: '1.1.0',
        packageName: 'run_builder',
      );
      const result = UpdateCheckResult(
        currentVersion: '1.1.0',
        packageName: 'run_builder',
        updateAvailable: true,
      );
      final msg = checker.formatUpdateMessage(result);
      expect(msg, contains('dart pub global activate run_builder'));
    });

    test('fetchVersions supports custom baseUrl and token env name', () async {
      Uri? requestedUri;
      final client = MockClient((request) async {
        requestedUri = request.url;
        return http.Response(
          jsonEncode({
            'versions': [
              {'version': '1.0.0'},
              {'version': '1.2.0-dev.1'},
              {'version': '1.1.0'},
            ],
          }),
          HttpStatus.ok,
        );
      });

      final versions = await UpdateChecker.fetchVersions(
        baseUrl: 'https://pub.custom.dev/',
        environment: const {'CUSTOM_TOKEN': 'secret'},
        httpClient: client,
        packageName: 'my_pkg',
        pubTokenName: 'CUSTOM_TOKEN',
      );

      expect(
        requestedUri.toString(),
        'https://pub.custom.dev/api/packages/my_pkg',
      );
      expect(versions, const ['1.0.0', '1.2.0-dev.1', '1.1.0']);
    });
  });
}
