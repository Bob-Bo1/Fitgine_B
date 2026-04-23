import 'dart:convert';

import 'garment_constants.dart';

/// 与 [kGarmentCategories] 键一致；新家庭 [garment_taxonomy.data] 的默认种子。
/// 「连衣裙」在「外套」下（见 docs/property_2.0）。
Map<String, dynamic> get kDefaultGarmentTaxonomyJson {
  return <String, dynamic>{
    '衣服': <String, dynamic>{
      'types': <String>[
        'T恤',
        '衬衫',
        '卫衣',
        '毛衣',
        '针织衫',
        '打底衫',
        '吊带',
        '背心',
        '睡衣',
        '运动衣',
      ],
      'key_attributes': <String>[
        'V领子',
        '圆领',
        '立领',
        '衬领',
        '长袖',
        '短袖',
        '无袖',
        '连帽',
      ],
    },
    '裤子': <String, dynamic>{
      'types': <String>[
        '牛仔裤',
        '休闲裤',
        '运动裤',
        '西裤',
        '半身裙',
        '工装裤',
      ],
      'key_attributes': <String>[
        '直筒',
        '阔腿',
        '束脚',
        '牛仔',
        '短款',
        '九分款',
        '长款',
      ],
    },
    '外套': <String, dynamic>{
      'types': <String>[
        '羽绒服',
        '棉服',
        '呢大衣',
        '牛仔外套',
        '皮衣',
        '西装外套',
        '冲锋衣',
        '休闲外套',
        '连衣裙',
      ],
      'key_attributes': <String>[
        '短款',
        '长款',
        '厚',
        '薄',
      ],
    },
    '鞋子': <String, dynamic>{
      'types': <String>[
        '篮球鞋',
        '跑步鞋',
        '皮鞋',
        '靴子',
        '凉鞋',
        '板鞋',
        '拖鞋',
      ],
      'key_attributes': <String>[
        '高帮',
        '低帮',
        '高跟',
        '低跟',
        '网格',
      ],
    },
    '包': <String, dynamic>{
      'types': <String>[
        '双肩包',
        '单肩包',
        '斜挎包',
        '手拿包',
        '腰包',
        '布袋',
      ],
      'key_attributes': <String>[
        '拉链',
        '纽扣',
      ],
    },
    '配饰': <String, dynamic>{
      'types': <String>[
        '围巾',
        '帽子',
        '手套',
        '袜子',
        '腰带',
      ],
      'key_attributes': <String>[],
    },
  };
}

String get kDefaultGarmentTaxonomyJsonString =>
    const JsonEncoder.withIndent('  ').convert(kDefaultGarmentTaxonomyJson);

/// 从 [data] 中读取某分类下的候选项（键为 `types` / `key_attributes`）。
List<String> taxonomyTypesForCategory(Map<String, dynamic> data, String category) {
  final String key = normalizeGarmentCategory(category);
  final Object? raw = data[key];
  if (raw is! Map) {
    return const <String>[];
  }
  final Object? t = raw['types'];
  if (t is! List) {
    return const <String>[];
  }
  return t.map((dynamic e) => e.toString().trim()).where((String s) => s.isNotEmpty).toList();
}

List<String> taxonomyKeyAttributesForCategory(
  Map<String, dynamic> data,
  String category,
) {
  final String key = normalizeGarmentCategory(category);
  final Object? raw = data[key];
  if (raw is! Map) {
    return const <String>[];
  }
  final Object? t = raw['key_attributes'];
  if (t is! List) {
    return const <String>[];
  }
  return t.map((dynamic e) => e.toString().trim()).where((String s) => s.isNotEmpty).toList();
}

/// 将任意 [data] 与默认合并：缺键的分类从默认补齐，便于老行升级。
Map<String, dynamic> mergeTaxonomyWithDefaults(Map<String, dynamic> data) {
  final Map<String, dynamic> def = kDefaultGarmentTaxonomyJson;
  final Map<String, dynamic> out = Map<String, dynamic>.from(data);
  for (final String cat in kGarmentCategories) {
    if (!out.containsKey(cat) || out[cat] is! Map) {
      out[cat] = def[cat];
    } else {
      final Map<String, dynamic> m = Map<String, dynamic>.from(
        (out[cat] as Map).map(
          (dynamic k, dynamic v) => MapEntry(k.toString(), v),
        ),
      );
      if (!m.containsKey('types') || m['types'] is! List) {
        m['types'] = (def[cat] as Map)['types'];
      }
      if (!m.containsKey('key_attributes') || m['key_attributes'] is! List) {
        m['key_attributes'] = (def[cat] as Map)['key_attributes'];
      }
      out[cat] = m;
    }
  }
  return out;
}
