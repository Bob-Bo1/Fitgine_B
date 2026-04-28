import 'package:flutter/material.dart';

import '../../shared/widgets/fitgenie_ui.dart';
import 'outfit_record_tabbed_list.dart';

/// 全部生成过的穿搭（含未加入穿搭库）。
class OutfitHistoryPage extends StatelessWidget {
  const OutfitHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return FitGeniePageScaffold(
      title: '历史穿搭',
      showBack: true,
      body: const OutfitRecordTabbedList(savedOnly: false),
    );
  }
}
