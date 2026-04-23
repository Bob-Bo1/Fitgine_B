import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class ForecastItem {
  const ForecastItem({
    required this.day,
    required this.icon,
    required this.temperature,
  });

  final String day;
  final String icon;
  final String temperature;
}

class WardrobeCategory {
  const WardrobeCategory({
    required this.name,
    required this.count,
    required this.icon,
    required this.backgroundColor,
    required this.toastMessage,
  });

  final String name;
  final String count;
  final String icon;
  final Color backgroundColor;
  final String toastMessage;
}

class QuickEntry {
  const QuickEntry({
    required this.title,
    required this.icon,
    required this.iconBackground,
    required this.items,
    required this.toastMessage,
  });

  final String title;
  final String icon;
  final Color iconBackground;
  final List<String> items;
  final String toastMessage;
}

class OutfitHistoryItem {
  const OutfitHistoryItem({
    required this.image,
    required this.date,
    required this.leftAction,
    required this.rightAction,
  });

  final String image;
  final String date;
  final String leftAction;
  final String rightAction;
}

class MemberItem {
  const MemberItem({
    required this.name,
    required this.avatar,
    required this.role,
    required this.roleColor,
    required this.roleBackground,
    required this.permission,
  });

  final String name;
  final String avatar;
  final String role;
  final Color roleColor;
  final Color roleBackground;
  final String permission;
}

class FavoriteItem {
  const FavoriteItem({
    required this.rank,
    required this.icon,
    required this.name,
    required this.countText,
    required this.progress,
    this.highlight = false,
  });

  final int rank;
  final String icon;
  final String name;
  final String countText;
  final double progress;
  final bool highlight;
}

class StyleUsageItem {
  const StyleUsageItem({
    required this.name,
    required this.percent,
    this.highlight = false,
  });

  final String name;
  final String percent;
  final bool highlight;
}

class BarPoint {
  const BarPoint({
    required this.label,
    required this.value,
    required this.heightFactor,
    this.highlight = false,
  });

  final String label;
  final String value;
  final double heightFactor;
  final bool highlight;
}

class OutfitSceneCopy {
  const OutfitSceneCopy({required this.reason, required this.weather});

  final String reason;
  final String weather;
}

const List<ForecastItem> homeForecast = <ForecastItem>[
  ForecastItem(day: '明天', icon: '⛅', temperature: '16° / 22°'),
  ForecastItem(day: '后天', icon: '🌧️', temperature: '14° / 19°'),
  ForecastItem(day: '周五', icon: '☁️', temperature: '15° / 20°'),
];

const List<WardrobeCategory> wardrobeCategories = <WardrobeCategory>[
  WardrobeCategory(
    name: '衣服',
    count: '12件',
    icon: '👔',
    backgroundColor: Color(0xFFE8F0FE),
    toastMessage: '已打开衣服分类，展示可穿上衣类衣物',
  ),
  WardrobeCategory(
    name: '裤子',
    count: '8件',
    icon: '👖',
    backgroundColor: Color(0xFFFEF3E7),
    toastMessage: '已切换到裤子分类，支持继续按风格筛选',
  ),
  WardrobeCategory(
    name: '外套',
    count: '5件',
    icon: '🧥',
    backgroundColor: Color(0xFFE8F8F2),
    toastMessage: '外套分类已高亮，适合当前温差天气',
  ),
  WardrobeCategory(
    name: '鞋子',
    count: '4件',
    icon: '👟',
    backgroundColor: Color(0xFFF0F4FF),
    toastMessage: '已打开鞋类分类',
  ),
  WardrobeCategory(
    name: '包',
    count: '3件',
    icon: '👜',
    backgroundColor: Color(0xFFFDECEE),
    toastMessage: '已打开包袋分类',
  ),
  WardrobeCategory(
    name: '配饰',
    count: '2件',
    icon: '💍',
    backgroundColor: Color(0xFFF5F0FF),
    toastMessage: '已打开配饰分类',
  ),
];

/// 添加衣物：颜色预设（可再配 TDInput 补充）。
const List<String> garmentColorOptions = <String>[
  '黑',
  '白',
  '灰',
  '蓝',
  '绿',
  '红',
  '黄',
  '棕',
  '米色',
  '粉',
  '紫',
  '其他',
];

/// 添加衣物：材质预设。
const List<String> garmentMaterialOptions = <String>[
  '棉',
  '麻',
  '羊毛',
  '牛仔',
  '化纤',
  '混纺',
  '皮革',
  '针织',
  '真丝',
  '羽绒',
  '其他',
];

const List<QuickEntry> quickEntries = <QuickEntry>[
  QuickEntry(
    title: '常用衣物',
    icon: '⭐',
    iconBackground: AppTheme.brandLight,
    items: <String>['👔', '👖', '🧥'],
    toastMessage: '已打开常用衣物详情',
  ),
  QuickEntry(
    title: '过季衣物',
    icon: '📦',
    iconBackground: Color(0xFFFEF3E7),
    items: <String>['🧣', '🧤', '🧢'],
    toastMessage: '已筛选出过季衣物，建议批量收纳',
  ),
];

const List<OutfitHistoryItem> outfitHistory = <OutfitHistoryItem>[
  OutfitHistoryItem(
    image: '👔',
    date: '昨天',
    leftAction: '收藏',
    rightAction: '再生成',
  ),
  OutfitHistoryItem(
    image: '👕',
    date: '周一',
    leftAction: '删除',
    rightAction: '分享',
  ),
  OutfitHistoryItem(
    image: '🧥',
    date: '周日',
    leftAction: '收藏',
    rightAction: '分享',
  ),
  OutfitHistoryItem(
    image: '👔',
    date: '周六',
    leftAction: '删除',
    rightAction: '重试',
  ),
  OutfitHistoryItem(
    image: '👕',
    date: '周五',
    leftAction: '收藏',
    rightAction: '分享',
  ),
];

const Map<String, OutfitSceneCopy> outfitSceneCopy = <String, OutfitSceneCopy>{
  '今日推荐': OutfitSceneCopy(
    reason: '系统综合 18°C 晴天、库存使用频率与爸爸的简约偏好，推荐轻通勤叠穿组合，兼顾办公室空调与早晚温差。',
    weather: '适配天气：15°C - 22°C · 晴朗微风',
  ),
  '通勤职场': OutfitSceneCopy(
    reason: '切换到通勤场景后，优先推荐风衣、西裤与皮鞋，保证正式感并避免重复使用本周已穿搭配。',
    weather: '适配天气：16°C - 21°C · 通勤 / 室内空调环境',
  ),
  '休闲出游': OutfitSceneCopy(
    reason: '休闲出游模式会降低正式度，保留舒适度更高的 T 恤、牛仔裤和轻薄外套组合。',
    weather: '适配天气：17°C - 24°C · 周末轻户外',
  ),
  '运动健身': OutfitSceneCopy(
    reason: '运动场景优先透气和便捷更换，建议轻薄上衣搭配运动长裤，减少厚重层叠。',
    weather: '适配天气：18°C - 23°C · 室外慢跑',
  ),
  '正式场合': OutfitSceneCopy(
    reason: '正式场合提高商务权重，优先选择衬衫、西裤和风衣，整体更稳重。',
    weather: '适配天气：15°C - 20°C · 室内会议 / 晚宴',
  ),
};

const List<MemberItem> familyMembers = <MemberItem>[
  MemberItem(
    name: '爸爸',
    avatar: '👨',
    role: '管理员',
    roleColor: AppTheme.brand,
    roleBackground: AppTheme.brandLight,
    permission: '可编辑所有衣物',
  ),
  MemberItem(
    name: '妈妈',
    avatar: '👩',
    role: '成员',
    roleColor: AppTheme.success,
    roleBackground: Color(0xFFE8F8F2),
    permission: '可编辑所有衣物',
  ),
  MemberItem(
    name: '女儿',
    avatar: '👧',
    role: '成员',
    roleColor: AppTheme.success,
    roleBackground: Color(0xFFE8F8F2),
    permission: '仅编辑自己衣物',
  ),
  MemberItem(
    name: '奶奶',
    avatar: '👵',
    role: '访客',
    roleColor: AppTheme.warning,
    roleBackground: Color(0xFFFEF3E7),
    permission: '仅查看儿童衣物',
  ),
];

const List<FavoriteItem> favoriteItems = <FavoriteItem>[
  FavoriteItem(
    rank: 1,
    icon: '👔',
    name: '浅蓝色商务衬衫',
    countText: '本月穿着 5 次',
    progress: 1,
    highlight: true,
  ),
  FavoriteItem(
    rank: 2,
    icon: '👖',
    name: '深色西裤',
    countText: '本月穿着 4 次',
    progress: 0.8,
    highlight: true,
  ),
  FavoriteItem(
    rank: 3,
    icon: '🧥',
    name: '卡其色风衣',
    countText: '本月穿着 3 次',
    progress: 0.6,
    highlight: true,
  ),
  FavoriteItem(
    rank: 4,
    icon: '👞',
    name: '黑色皮鞋',
    countText: '本月穿着 3 次',
    progress: 0.6,
  ),
  FavoriteItem(
    rank: 5,
    icon: '👕',
    name: '白色T恤',
    countText: '本月穿着 2 次',
    progress: 0.4,
  ),
];

const List<StyleUsageItem> styleUsage = <StyleUsageItem>[
  StyleUsageItem(name: '简约', percent: '45%', highlight: true),
  StyleUsageItem(name: '商务', percent: '35%', highlight: true),
  StyleUsageItem(name: '休闲', percent: '15%'),
  StyleUsageItem(name: '运动', percent: '5%'),
];

const List<BarPoint> monthlyBarPoints = <BarPoint>[
  BarPoint(label: '第1周', value: '2', heightFactor: 0.4),
  BarPoint(label: '第2周', value: '4', heightFactor: 0.8, highlight: true),
  BarPoint(label: '第3周', value: '3', heightFactor: 0.6),
  BarPoint(label: '第4周', value: '5', heightFactor: 1),
];

const List<BarPoint> weeklyBarPoints = <BarPoint>[
  BarPoint(label: '周一', value: '4', heightFactor: 0.55),
  BarPoint(label: '周二', value: '6', heightFactor: 0.82),
  BarPoint(label: '周三', value: '5', heightFactor: 0.7),
  BarPoint(label: '周四', value: '7', heightFactor: 0.95, highlight: true),
];

const List<String> tryOnOutfits = <String>['👔', '👕', '🧥', '🥼'];
const List<String> addPhotoPlaceholders = <String>['👔', '👕', '🧥'];
const List<String> addSeasons = <String>['春季', '夏季', '秋季', '冬季'];
const List<String> addStyles = <String>['简约', '商务', '休闲', '复古', '运动'];
const List<String> frequencyOptions = <String>['高频', '中频', '低频'];
const List<String> washStatusOptions = <String>['可直接穿着', '待清洗', '送洗中'];
const List<String> memberOptions = <String>['全部成员', '爸爸', '妈妈', '女儿'];
const List<String> homeFilterOptions = <String>[
  '春季',
  '通勤',
  '周末出游',
  '简约',
  '商务',
  '运动',
];
const List<String> homeScenes = <String>[
  '今日穿搭',
  '上班通勤',
  '周末出游',
  '运动健身',
  '正式场合',
];
const List<String> matchingScenes = <String>[
  '今日推荐',
  '通勤职场',
  '休闲出游',
  '运动健身',
  '正式场合',
];
const List<String> matchingFilterOptions = <String>[
  '优先当季',
  '避免重复',
  '简约风格',
  '爸爸',
];
