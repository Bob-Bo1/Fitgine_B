import 'dart:convert';

/// Coze 天气工作流返回的快照（见 docs/develope.md 3.2.3、docs/cozeweather.md）。
class WeatherDailyItem {
  const WeatherDailyItem({
    required this.dayLabel,
    required this.iconEmoji,
    required this.tempRangeText,
  });

  final String dayLabel;
  final String iconEmoji;
  final String tempRangeText;

  factory WeatherDailyItem.fromJson(Map<String, dynamic> json) {
    return WeatherDailyItem(
      dayLabel: _stringOf(json['day_label'] ?? json['dayLabel']),
      iconEmoji: _stringOf(json['icon_emoji'] ?? json['iconEmoji'], fallback: '⛅'),
      tempRangeText: _stringOf(
        json['temp_range_text'] ?? json['tempRangeText'],
        fallback: '--',
      ),
    );
  }
}

class WeatherSnapshot {
  const WeatherSnapshot({
    this.locationLabel,
    this.currentTempC,
    this.feelsLikeTempC,
    this.conditionText,
    this.conditionEmoji,
    this.humidityPercent,
    this.windText,
    this.rainTimeHint,
    this.daily = const <WeatherDailyItem>[],
    this.temperatureForAi,
    this.weatherSummaryForAi,
    this.insightText,
  });

  final String? locationLabel;
  final double? currentTempC;
  final double? feelsLikeTempC;
  final String? conditionText;
  final String? conditionEmoji;
  final int? humidityPercent;
  final String? windText;
  /// 降雨时段提示（如“17:00后有雨”），由工作流返回时优先展示。
  final String? rainTimeHint;
  final List<WeatherDailyItem> daily;
  final double? temperatureForAi;
  final String? weatherSummaryForAi;
  final String? insightText;

  String get _todayWeatherBrief {
    final String? cond = conditionText?.trim();
    final double? t = currentTempC ?? temperatureForAi;
    final String core;
    if (t != null && cond != null && cond.isNotEmpty) {
      core = '今日${t.round()}℃，$cond';
    } else if (t != null) {
      core = '今日${t.round()}℃';
    } else if (cond != null && cond.isNotEmpty) {
      core = '今日$cond';
    } else {
      core = '今日天气暂无详细数据';
    }
    final String? feel = _feelsLikeText;
    final String? rain = _rainTimeText;
    if (feel != null && rain != null) {
      return '$core，$feel，$rain';
    }
    if (feel != null) {
      return '$core，$feel';
    }
    if (rain != null) {
      return '$core，$rain';
    }
    return core;
  }

  String? get _feelsLikeText {
    final double? f = feelsLikeTempC;
    if (f == null) {
      return null;
    }
    return '体感约${f.round()}℃';
  }

  String? get _rainTimeText {
    final String? fromApi = rainTimeHint?.trim();
    if (fromApi != null && fromApi.isNotEmpty) {
      return fromApi;
    }
    if (_rainLikely) {
      return '今日有降雨可能';
    }
    return null;
  }

  bool get _rainLikely {
    final String cond = (conditionText ?? '').toLowerCase();
    const List<String> rainKeys = <String>[
      '雨',
      '雷',
      '阵雨',
      '暴雨',
      'rain',
      'shower',
      'storm',
      'thunder',
      'drizzle',
    ];
    for (final String k in rainKeys) {
      if (cond.contains(k)) {
        return true;
      }
    }
    if (daily.isNotEmpty) {
      final String icon = daily.first.iconEmoji;
      if (icon.contains('🌧') ||
          icon.contains('⛈') ||
          icon.contains('🌦') ||
          icon.contains('🌩')) {
        return true;
      }
    }
    return false;
  }

  String get todayWeatherLine => _todayWeatherBrief;

  String get todayOutfitAdviceLine {
    final String? rainAt = _rainTimeText;
    if (_rainLikely) {
      if (rainAt != null && rainAt.isNotEmpty) {
        return '建议优先防水外套或可叠穿薄外套，$rainAt，鞋子尽量防滑防泼水。';
      }
      return '建议优先防水外套或可叠穿薄外套，鞋子尽量防滑防泼水。';
    }
    final double? t = currentTempC ?? temperatureForAi;
    if (t == null) {
      return '建议按体感选择可增减层次的搭配，优先分层穿法。';
    }
    if (t < 12) {
      return '体感偏冷，建议针织打底 + 保暖外套。';
    }
    if (t < 20) {
      return '温差可能偏大，建议长袖内搭 + 轻薄外套。';
    }
    if (t < 27) {
      return '体感舒适，建议单穿或薄外搭。';
    }
    return '天气偏热，建议透气短袖，并注意防晒。';
  }

  String get todayOutfitReminderLine {
    return '$todayWeatherLine，$todayOutfitAdviceLine';
  }

  /// 与穿搭推荐工作流（develope.md 3.2.2）入参对齐；调用时再补 `user_id`。
  Map<String, Object?> recommendationWorkflowInputs(String scene) {
    final String? summary = weatherSummaryForAi?.trim();
    final String w = (summary != null && summary.isNotEmpty)
        ? summary
        : '${currentTempC?.round() ?? temperatureForAi?.round() ?? ''}℃ ${conditionText ?? ''}'
            .trim();
    return <String, Object?>{
      'scene': scene,
      'weather': w,
      'temperature': temperatureForAi ?? currentTempC,
    };
  }

  /// 搭配页底部「适配天气」一行；供穿搭推荐 Coze 与 UI 共用。
  String get outfitDisplayLine {
    final String? summary = weatherSummaryForAi?.trim();
    if (summary != null && summary.isNotEmpty) {
      return '适配天气：$summary';
    }
    final double? t = temperatureForAi ?? currentTempC;
    final String cond = (conditionText ?? '').trim();
    if (t != null) {
      final int r = t.round();
      if (cond.isNotEmpty) {
        return '适配天气：$r℃ · $cond';
      }
      return '适配天气：$r℃';
    }
    if (cond.isNotEmpty) {
      return '适配天气：$cond';
    }
    return '适配天气：暂无数据';
  }

  /// 未配置工作流时的占位展示用。
  static WeatherSnapshot fallbackMock() {
    return WeatherSnapshot(
      locationLabel: '定位未开启',
      currentTempC: 18,
      feelsLikeTempC: 17,
      conditionText: '晴朗',
      conditionEmoji: '☀️',
      humidityPercent: 45,
      windText: '微风 2级',
      rainTimeHint: null,
      daily: const <WeatherDailyItem>[
        WeatherDailyItem(
          dayLabel: '明天',
          iconEmoji: '⛅',
          tempRangeText: '16° / 22°',
        ),
        WeatherDailyItem(
          dayLabel: '后天',
          iconEmoji: '🌧️',
          tempRangeText: '14° / 19°',
        ),
        WeatherDailyItem(
          dayLabel: '周五',
          iconEmoji: '☁️',
          tempRangeText: '15° / 20°',
        ),
      ],
      temperatureForAi: 18,
      weatherSummaryForAi: '18℃ 晴朗',
      insightText: null,
    );
  }

  factory WeatherSnapshot.fromJson(Map<String, dynamic> json) {
    final List<WeatherDailyItem> daily = <WeatherDailyItem>[];
    final dynamic rawDaily = json['daily'];
    if (rawDaily is List<dynamic>) {
      for (final dynamic e in rawDaily) {
        if (e is Map<String, dynamic>) {
          daily.add(WeatherDailyItem.fromJson(e));
        } else if (e is Map) {
          daily.add(
            WeatherDailyItem.fromJson(
              Map<String, dynamic>.from(
                e.map((k, v) => MapEntry(k.toString(), v)),
              ),
            ),
          );
        }
      }
    }

    return WeatherSnapshot(
      locationLabel: _nullableString(json['location_label'] ?? json['locationLabel']),
      currentTempC: _nullableDouble(json['current_temp_c'] ?? json['currentTempC']),
      feelsLikeTempC: _nullableDouble(
        json['feels_like_temp_c'] ??
            json['feelsLikeTempC'] ??
            json['apparent_temp_c'] ??
            json['apparentTempC'],
      ),
      conditionText: _nullableString(json['condition_text'] ?? json['conditionText']),
      conditionEmoji: _nullableString(json['condition_emoji'] ?? json['conditionEmoji']),
      humidityPercent: _coerceOptionalInt(json['humidity_percent'] ?? json['humidityPercent']),
      windText: _coerceOptionalString(json['wind_text'] ?? json['windText']),
      rainTimeHint: _coerceOptionalString(
        json['rain_time_hint'] ??
            json['rainTimeHint'] ??
            json['rain_window'] ??
            json['rainWindow'] ??
            json['rain_time'] ??
            json['rainTime'],
      ),
      daily: daily,
      temperatureForAi:
          _nullableDouble(json['temperature_for_ai'] ?? json['temperatureForAi']),
      weatherSummaryForAi:
          _nullableString(json['weather_summary_for_ai'] ?? json['weatherSummaryForAi']),
      insightText: _coerceOptionalString(json['insight_text'] ?? json['insightText']),
    );
  }

  /// 若响应中含非空的 `error_message` / 非零 `error_code`，抛出 [Exception]。
  static void assertNoCozeWorkflowError(Map<String, dynamic> root) {
    Map<String, dynamic> m = Map<String, dynamic>.from(root);
    for (int i = 0; i < 6; i++) {
      final dynamic em = m['error_message'] ?? m['errorMessage'];
      if (em != null) {
        final String? t = _coerceOptionalString(em);
        if (t != null && t.isNotEmpty) {
          throw Exception(t);
        }
      }
      final dynamic ec = m['error_code'] ?? m['errorCode'];
      if (ec != null) {
        if (ec is num && ec != 0) {
          throw Exception('天气工作流 error_code: $ec');
        }
        if (ec is String) {
          final String s = ec.trim();
          if (s.isNotEmpty &&
              s != '0' &&
              s.toLowerCase() != 'null' &&
              s != 'false') {
            throw Exception('天气工作流 error_code: $s');
          }
        }
      }
      final Map<String, dynamic>? next = _unwrapOneLevel(m);
      if (next == null) {
        return;
      }
      m = next;
    }
  }

  /// 解包 Coze 可能返回的 `data` / `result` / `output` 等外层。
  static WeatherSnapshot? tryParseResponseBody(Map<String, dynamic> root) {
    Map<String, dynamic> m = Map<String, dynamic>.from(root);
    for (int i = 0; i < 5; i++) {
      if (_looksLikeWeatherPayload(m)) {
        return WeatherSnapshot.fromJson(m);
      }
      final Map<String, dynamic>? next = _unwrapOneLevel(m);
      if (next == null) {
        break;
      }
      m = next;
    }
    if (_looksLikeWeatherPayload(m)) {
      return WeatherSnapshot.fromJson(m);
    }
    return null;
  }
}

bool _looksLikeWeatherPayload(Map<String, dynamic> m) {
  return m.containsKey('current_temp_c') ||
      m.containsKey('currentTempC') ||
      m.containsKey('feels_like_temp_c') ||
      m.containsKey('feelsLikeTempC') ||
      m.containsKey('rain_time_hint') ||
      m.containsKey('rainTimeHint') ||
      m.containsKey('weather_summary_for_ai') ||
      m.containsKey('weatherSummaryForAi') ||
      m.containsKey('daily');
}

Map<String, dynamic>? _unwrapOneLevel(Map<String, dynamic> m) {
  for (final String k in <String>['data', 'result', 'output', 'body']) {
    final dynamic v = m[k];
    if (v is Map<String, dynamic>) {
      return Map<String, dynamic>.from(v);
    }
    if (v is Map) {
      return Map<String, dynamic>.from(
        v.map((dynamic k2, dynamic v2) => MapEntry(k2.toString(), v2)),
      );
    }
  }
  return null;
}

String _stringOf(dynamic v, {String fallback = ''}) {
  if (v == null) {
    return fallback;
  }
  final String s = v.toString().trim();
  return s.isEmpty ? fallback : s;
}

String? _nullableString(dynamic v) {
  if (v == null) {
    return null;
  }
  final String s = v.toString().trim();
  return s.isEmpty ? null : s;
}

/// Coze 控制台里可能标成 object 的字段：兼容 string / number / 单层 map。
String? _coerceOptionalString(dynamic v) {
  if (v == null) {
    return null;
  }
  if (v is String) {
    final String t = v.trim();
    return t.isEmpty ? null : t;
  }
  if (v is Map) {
    final Map<String, dynamic> m = Map<String, dynamic>.from(
      v.map((dynamic k, dynamic val) => MapEntry(k.toString(), val)),
    );
    for (final String key in <String>['text', 'value', 'message', 'content']) {
      final dynamic inner = m[key];
      if (inner is String && inner.trim().isNotEmpty) {
        return inner.trim();
      }
    }
    if (m.isEmpty) {
      return null;
    }
    return jsonEncode(m);
  }
  final String s = v.toString().trim();
  return s.isEmpty ? null : s;
}

int? _coerceOptionalInt(dynamic v) {
  if (v == null) {
    return null;
  }
  if (v is int) {
    return v;
  }
  if (v is num) {
    return v.round();
  }
  if (v is String) {
    return int.tryParse(v.trim());
  }
  if (v is Map) {
    final Map<String, dynamic> m = Map<String, dynamic>.from(
      v.map((dynamic k, dynamic val) => MapEntry(k.toString(), val)),
    );
    return _coerceOptionalInt(
      m['value'] ?? m['percent'] ?? m['humidity'] ?? m['humidity_percent'],
    );
  }
  return int.tryParse(v.toString().trim());
}

double? _nullableDouble(dynamic v) {
  if (v == null) {
    return null;
  }
  if (v is num) {
    return v.toDouble();
  }
  return double.tryParse(v.toString().trim());
}

/// 无工作流 [insight_text] 时，根据当前气温生成简短提醒。
String weatherInsightClientFallback(double? tempC) {
  if (tempC == null) {
    return '开启定位并配置天气工作流后，将结合实时气温给出叠穿建议。';
  }
  if (tempC < 8) {
    return '气温较低，注意保暖，建议外穿厚外套与防风层。';
  }
  if (tempC < 16) {
    return '早晚温差可能较大，建议优先选择可叠穿外套。';
  }
  if (tempC < 24) {
    return '体感较舒适，可按场景搭配薄外套或单衣。';
  }
  return '天气偏热，建议选择透气面料并注意防晒与补水。';
}
