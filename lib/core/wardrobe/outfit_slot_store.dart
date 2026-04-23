import 'package:shared_preferences/shared_preferences.dart';

import 'garment_constants.dart';

const String _kOutfitSlotsKey = 'outfit_slot_selection_v1';

/// 首页穿搭槽位多选（持久化）。默认：衣服、裤子、鞋。
class OutfitSlotStore {
  OutfitSlotStore();

  Future<Set<String>> getSlots() async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    final List<String>? raw = p.getStringList(_kOutfitSlotsKey);
    if (raw == null || raw.isEmpty) {
      return <String>{'衣服', '裤子', '鞋子'};
    }
    final Set<String> next = raw.toSet();
    next.removeWhere((String e) => !kGarmentCategories.contains(e));
    if (next.isEmpty) {
      return <String>{'衣服', '裤子', '鞋子'};
    }
    return next;
  }

  Future<void> setSlots(Set<String> slots) async {
    final SharedPreferences p = await SharedPreferences.getInstance();
    final List<String> list = slots
        .where((String e) => kGarmentCategories.contains(e))
        .toList()
      ..sort();
    await p.setStringList(_kOutfitSlotsKey, list);
  }
}
