import 'package:cli_update/src/util/parse_duration.dart';
import 'package:json_annotation/json_annotation.dart';

part 'cli_update_config.g.dart';

@JsonSerializable(createToJson: false)
class const CliUpdateConfig({
  @JsonKey(name: 'cache_file_name') final String? cacheFileName,
  @JsonKey(fromJson: parseDuration) final Duration? frequency,
  @JsonKey(name: 'pub_token_name') final String? pubTokenName,
}) {
  factory CliUpdateConfig.fromJson(Map<String, dynamic> json) =>
      _$CliUpdateConfigFromJson(json);
}
