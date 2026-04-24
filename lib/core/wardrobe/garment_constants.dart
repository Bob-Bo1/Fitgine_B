/// 衣橱品类六分类（与 `garments.category`、首页穿搭槽位一致）。
const List<String> kGarmentCategories = <String>[
  '衣服',
  '裤子',
  '外套',
  '鞋子',
  '包',
  '配饰',
];

/// 与原型/选品类标题「上衣」等对齐（[kGarmentCategories] 键为库内品类）。
const Map<String, String> kCategoryShortLabel = <String, String>{
  '衣服': '上衣',
  '裤子': '裤子',
  '外套': '外套',
  '鞋子': '鞋',
  '包': '包',
  '配饰': '配饰',
};

/// 与 [washStatusOptions] 第一项一致，表示可参与默认穿搭候选。
const String kWearableWashStatus = '可直接穿着';

/// 将识别/旧版大类文案归一到 [kGarmentCategories]。
String normalizeGarmentCategory(String? raw) {
  final String s = raw?.trim() ?? '';
  if (s.isEmpty) {
    return kGarmentCategories.first;
  }
  if (kGarmentCategories.contains(s)) {
    return s;
  }
  switch (s) {
    case '上装':
    case '上衣':
      return '衣服';
    case '鞋':
    case '靴子':
      return '鞋子';
    case '配饰':
      return '配饰';
    case '裤子':
    case '外套':
    case '包':
    case '衣服':
    case '鞋子':
      return s;
    default:
      if (s.contains('鞋') || s.contains('靴') || s.contains('凉鞋')) {
        return '鞋子';
      }
      if (s.contains('包') || s.contains('袋')) {
        return '包';
      }
      if (s.contains('裤')) {
        return '裤子';
      }
      if (s.contains('外套') || s.contains('大衣') || s.contains('夹克')) {
        return '外套';
      }
      return '衣服';
  }
}
