import 'package:flutter_test/flutter_test.dart';

import 'package:fitgenie_b/data/models/weather_snapshot.dart';

void main() {
  group('WeatherSnapshot', () {
    test('tryParseResponseBody unwraps data and parses fields', () {
      final WeatherSnapshot? s = WeatherSnapshot.tryParseResponseBody(
        <String, dynamic>{
          'code': 0,
          'data': <String, dynamic>{
            'location_label': '上海市',
            'current_temp_c': 18.4,
            'condition_text': '晴',
            'condition_emoji': '☀️',
            'humidity_percent': 45,
            'wind_text': '微风 2级',
            'temperature_for_ai': 18.0,
            'weather_summary_for_ai': '18℃ 晴',
            'daily': <dynamic>[
              <String, dynamic>{
                'day_label': '明天',
                'icon_emoji': '⛅',
                'temp_range_text': '16° / 22°',
              },
            ],
          },
        },
      );
      expect(s, isNotNull);
      expect(s!.locationLabel, '上海市');
      expect(s.currentTempC, closeTo(18.4, 0.01));
      expect(s.daily.length, 1);
      expect(s.outfitDisplayLine, '适配天气：18℃ 晴');
      expect(
        s.recommendationWorkflowInputs('通勤')['temperature'],
        closeTo(18.0, 0.01),
      );
    });

    test('weatherInsightClientFallback covers bands', () {
      expect(weatherInsightClientFallback(null).isNotEmpty, isTrue);
      expect(weatherInsightClientFallback(5.0).contains('保暖'), isTrue);
      expect(weatherInsightClientFallback(30.0).contains('热'), isTrue);
    });
  });
}
