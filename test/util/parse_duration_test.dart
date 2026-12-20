import 'package:cli_update/src/util/parse_duration.dart';
import 'package:test/test.dart';

void main() {
  final examples = {
    '1h30m45s': const Duration(hours: 1, minutes: 30, seconds: 45),
    '4h': const Duration(hours: 4),
    '2d 4h 15m': const Duration(days: 2, hours: 4, minutes: 15),
  };

  final invalidExamples = ['3600', '4hr', '2 minutes', '4 h'];

  test('test valid durations', () {
    for (final entry in examples.entries) {
      expect(parseDuration(entry.key), entry.value);
    }
  });

  test('test invalid durations', () {
    for (final entry in invalidExamples) {
      expect(() => parseDuration(entry), throwsException);
    }
  });
}
