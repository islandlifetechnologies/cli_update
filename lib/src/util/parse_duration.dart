Duration parseDuration(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) {
    throw const FormatException('Duration string cannot be empty');
  }

  var isNegative = false;
  var working = trimmed;
  if (working.startsWith('-')) {
    isNegative = true;
    working = working.substring(1);
  } else if (working.startsWith('+')) {
    working = working.substring(1);
  }

  final regex = RegExp(r'(\d+)(w|d|h|m|s|ms|us)', caseSensitive: false);
  final matches = regex.allMatches(working).toList();

  // Verify the entire string was matched (ignoring whitespace)
  final matchedText = matches.map((m) => m.group(0)).join();
  if (matchedText != working.replaceAll(RegExp(r'\s+'), '')) {
    throw FormatException('Invalid duration format: $input');
  }

  var total = Duration.zero;
  for (final match in matches) {
    final value = int.parse(match.group(1)!);
    final unit = match.group(2)!.toLowerCase();

    total += switch (unit) {
      'w' => Duration(days: value * 7),
      'd' => Duration(days: value),
      'h' => Duration(hours: value),
      'm' => Duration(minutes: value),
      's' => Duration(seconds: value),
      'ms' => Duration(milliseconds: value),
      'us' => Duration(microseconds: value),
      _ => throw FormatException('Unknown unit: $unit'),
    };
  }

  return isNegative ? -total : total;
}
