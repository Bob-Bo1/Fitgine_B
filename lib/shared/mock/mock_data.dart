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

/// 智能穿搭可选场景，与添加衣物「风格」`addStyles` 五项一致。
const Map<String, OutfitSceneCopy> outfitSceneCopy = <String, OutfitSceneCopy>{
  '居家': OutfitSceneCopy(
    reason: '居家场景以舒适、易活动为主，推荐柔软上衣与卫裤/家居裤等组合，避免过紧或难打理单品。',
    weather: '适配天气：18°C - 26°C · 室内为主',
  ),
  '运动': OutfitSceneCopy(
    reason: '运动场景优先透气与便于更换，建议轻薄上装搭配运动下装，减少厚重层叠与配饰。',
    weather: '适配天气：16°C - 28°C · 室外或健身房',
  ),
  '正式': OutfitSceneCopy(
    reason: '正式场景提高商务/礼仪权重，优先推荐衬衫、西裤/西装与简约鞋履，整体稳重不花哨。',
    weather: '适配天气：15°C - 22°C · 会议 / 重要会面',
  ),
  '通勤': OutfitSceneCopy(
    reason: '通勤场景兼顾办公得体与一天活动量，可叠穿薄外套、衬衫与休闲西裤/皮鞋，注意温差。',
    weather: '适配天气：14°C - 24°C · 上下班途中与室内空调',
  ),
  '休闲': OutfitSceneCopy(
    reason: '休闲场景正式度适中，适合 T 恤、卫衣、牛仔裤与轻薄外套等组合，兼顾舒适与外出观感。',
    weather: '适配天气：16°C - 26°C · 周末 / 社交 / 轻户外',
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
/// 添加/编辑衣物页「风格」候选项（与 Supabase `garments.styles` 存同一套文案）。
const List<String> addStyles = <String>['居家', '运动', '正式', '通勤', '休闲'];

/// 旧版添加页风格 -> 新版 [addStyles]，用于编辑旧数据与识别结果预填。
const Map<String, String> kLegacyGarmentStyleToNew = <String, String>{
  '简约': '休闲',
  '商务': '正式',
  '复古': '休闲',
  '运动': '运动',
  '休闲': '休闲',
};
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
  '居家',
  '运动',
  '正式',
  '通勤',
  '休闲',
];
const List<String> matchingScenes = <String>[
  '居家',
  '运动',
  '正式',
  '通勤',
  '休闲',
];
const List<String> matchingFilterOptions = <String>[
  '优先当季',
  '避免重复',
  '简约风格',
  '爸爸',
];
