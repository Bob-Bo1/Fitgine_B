import 'package:shared_preferences/shared_preferences.dart';

import '../../data/weather_city_options.dart';

const String _kWeatherSelectedCityKey = 'weather_selected_city';

/// 持久化用户选择的天气城市（中文名）。
class WeatherCityStore {
  WeatherCityStore();

  Future<String> getSelectedCity() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    final String? v = p.getString(_kWeatherSelectedCityKey);
    if (v == null || v.trim().isEmpty) {
      return kDefaultWeatherCity;
    }
    final String t = v.trim();
    if (!kWeatherCityOptions.contains(t)) {
      return kDefaultWeatherCity;
    }
    return t;
  }

  Future<void> setSelectedCity(String city) async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.setString(_kWeatherSelectedCityKey, city.trim());
  }
}
