import 'package:flutter/material.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/fitgenie_ui.dart';
import 'outfit_record_tabbed_list.dart';

/// 用户主动保存的穿搭（is_saved）。
class OutfitLibraryPage extends StatelessWidget {
  const OutfitLibraryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return FitGeniePageScaffold(
      title: '穿搭库',
      showBack: true,
      rightAction: TextButton(
        onPressed: () {
          Navigator.of(context).pushNamed(AppRoutes.outfitHistory);
        },
        child: const Text(
          '历史穿搭',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: AppTheme.brand,
          ),
        ),
      ),
      body: const OutfitRecordTabbedList(savedOnly: true),
    );
  }
}
