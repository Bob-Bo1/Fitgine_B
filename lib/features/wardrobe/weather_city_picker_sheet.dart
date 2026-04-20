import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/weather_city_options.dart';

/// 底部弹层：搜索 + 城市列表，选中后回调（由调用方负责 pop）。
class WeatherCityPickerSheet extends StatefulWidget {
  const WeatherCityPickerSheet({
    super.key,
    required this.selectedCity,
    required this.onCitySelected,
  });

  final String selectedCity;
  final ValueChanged<String> onCitySelected;

  @override
  State<WeatherCityPickerSheet> createState() => _WeatherCityPickerSheetState();
}

class _WeatherCityPickerSheetState extends State<WeatherCityPickerSheet> {
  final TextEditingController _search = TextEditingController();
  late List<String> _filtered;

  @override
  void initState() {
    super.initState();
    _filtered = List<String>.from(kWeatherCityOptions);
    _search.addListener(_applyFilter);
  }

  @override
  void dispose() {
    _search.removeListener(_applyFilter);
    _search.dispose();
    super.dispose();
  }

  void _applyFilter() {
    final String q = _search.text.trim();
    setState(() {
      if (q.isEmpty) {
        _filtered = List<String>.from(kWeatherCityOptions);
      } else {
        _filtered = kWeatherCityOptions
            .where((String c) => c.contains(q))
            .toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: mq.size.height * 0.72,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(
                children: <Widget>[
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '选择城市',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.gray10,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: AppTheme.gray7),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  hintText: '搜索城市',
                  hintStyle: const TextStyle(color: AppTheme.gray7),
                  prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.gray7),
                  filled: true,
                  fillColor: AppTheme.gray1,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ),
            Expanded(
              child: _filtered.isEmpty
                  ? const Center(
                      child: Text(
                        '无匹配城市',
                        style: TextStyle(color: AppTheme.gray7),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: _filtered.length,
                      separatorBuilder: (BuildContext context, int index) =>
                          const Divider(height: 1),
                      itemBuilder: (BuildContext context, int index) {
                        final String city = _filtered[index];
                        final bool sel = city == widget.selectedCity;
                        return ListTile(
                          title: Text(
                            city,
                            style: TextStyle(
                              fontWeight:
                                  sel ? FontWeight.w600 : FontWeight.w400,
                              color: sel ? AppTheme.brand : AppTheme.gray10,
                            ),
                          ),
                          trailing: sel
                              ? const Icon(Icons.check_rounded, color: AppTheme.brand)
                              : null,
                          onTap: () => widget.onCitySelected(city),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
