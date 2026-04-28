import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../family/family_manage_cache.dart';
import '../wardrobe/garment_detail_cache.dart';
import '../wardrobe/wardrobe_list_cache.dart';
import '../../data/repositories/garment_repository.dart';
import 'fitgenie_disk_cache.dart';
import '../wardrobe/garment_list_thumb_reprocess_cache.dart';

/// 用户手动触发的「清除 Supabase 数据与网络图片的本地落盘/内存缓存」。
class UserManagedCache {
  UserManagedCache._();

  static Future<void> clearAll() async {
    WardrobeListCache.clearMemory();
    GarmentDetailCache.clearMemory();
    FamilyManageCache.clearMemory();
    await FitgenieDiskCache.clearSupabaseCacheDirectory();
    await FitgenieImageCache.clearAll();
    GarmentListThumbReprocessCache.clear();
    GarmentRepository.clearSignedUrlMemoryCache();
  }
}

/// 与 [UserManagedCache] 共用同一名称池；必须 [ImageCacheManager] 才能配合
/// [CachedNetworkImage] 的 [memCacheWidth]/[maxWidthDiskCache] 解码缩略图。
class FitgenieImageCache extends CacheManager with ImageCacheManager {
  FitgenieImageCache._()
      : super(
          Config(
            'fitgeniePersistentImageCache',
            stalePeriod: const Duration(days: 365 * 30),
            maxNrOfCacheObjects: 200000,
            fileService: HttpFileService(),
          ),
        );

  static final FitgenieImageCache _instance = FitgenieImageCache._();

  static FitgenieImageCache get manager => _instance;

  /// 与 Supabase 签名 URL 解耦的磁盘缓存键（路径级），避免杀进程后 URL 刷新导致整表重下。
  static String cacheKeyGarmentImagePath(String storagePath) {
    return 'garment-img:${storagePath.trim()}';
  }

  static String cacheKeyOutfitTryonPath(String storagePath) {
    return 'outfit-tryon:${storagePath.trim()}';
  }

  static Future<void> clearAll() async {
    try {
      await manager.emptyCache();
    } catch (_) {
      // ignore
    }
    try {
      await DefaultCacheManager().emptyCache();
    } catch (_) {
      // ignore
    }
  }
}
