import '../../data/models/garment.dart';
import '../../data/repositories/garment_repository.dart';
import '../wardrobe/garment_constants.dart';

const int kVirtualTryonSchemaVersion = 1;

/// 签名 URL 有效期（秒）。
///
/// 扣子侧常校验 `items[].image_url` **必须为 https**，不可用 `data:`；生图排队较久时需足够长，
/// 避免拉图时过期。若仍报拉取超时，需在扣子/网络侧优化（或改为工作流接受 base64 另字段）。
const int kVirtualTryonSignedUrlExpiresInSeconds = 86400;

/// 组装 [CozeVirtualTryonService] 内层 `payload`（与 `docs/coze_virtual_tryon_workflow.md` 一致）。
class VirtualTryonPayload {
  const VirtualTryonPayload._();

  /// [modelGender] 为 `male` 或 `female`。
  /// [garments] 会按 [kGarmentCategories] 顺序稳定排序（上装→下装→外搭…）。
  static Future<VirtualTryonBuildResult> build({
    required List<Garment> garments,
    required String modelGender,
    String locale = 'zh-CN',
  }) async {
    final String mg = modelGender.trim().toLowerCase();
    if (mg != 'male' && mg != 'female') {
      return const VirtualTryonBuildResult.failure('模特性别需为 male 或 female');
    }
    if (garments.isEmpty) {
      return const VirtualTryonBuildResult.failure('没有可试穿的衣物');
    }
    final List<Garment> ordered = _sortByCategoryOrder(
      List<Garment>.from(garments),
    );
    final GarmentRepository repo = GarmentRepository();
    final List<Map<String, Object?>> items = <Map<String, Object?>>[];
    for (final Garment g in ordered) {
      final String? path = g.imagePathMaster?.trim().isNotEmpty == true
          ? g.imagePathMaster
          : g.imagePath;
      if (path == null || path.trim().isEmpty) {
        return VirtualTryonBuildResult.failure('「${g.name}」无可用主图/原图，无法生成试穿图');
      }
      try {
        final String imageUrl = await repo.createSignedImageUrl(
          path.trim(),
          expiresInSeconds: kVirtualTryonSignedUrlExpiresInSeconds,
        );
        final String trimmed = imageUrl.trim();
        if (!trimmed.toLowerCase().startsWith('https://')) {
          return VirtualTryonBuildResult.failure(
            '「${g.name}」图链须为 https（当前扣子工作流要求），请检查 Storage 配置',
          );
        }
        final String? slot = _imageSlotForCategory(g.category);
        final Map<String, Object?> item = <String, Object?>{
          'garment_id': g.id,
          'name': g.name,
          'category': g.category,
          'image_url': trimmed,
        };
        if (slot != null) {
          item['image_slot'] = slot;
        }
        items.add(item);
      } catch (e) {
        return VirtualTryonBuildResult.failure('「${g.name}」图链签名失败: $e');
      }
    }
    final Map<String, Object?> out = <String, Object?>{
      'schema_version': kVirtualTryonSchemaVersion,
      'model_gender': mg,
      'items': items,
    };
    if (locale.isNotEmpty) {
      out['locale'] = locale;
    }
    return VirtualTryonBuildResult.success(out);
  }

  static String? _imageSlotForCategory(String category) {
    switch (category) {
      case '衣服':
        return 'top';
      case '裤子':
        return 'bottom';
      case '外套':
        return 'outer';
      case '鞋子':
        return 'shoes';
      case '包':
        return 'bag';
      case '配饰':
        return 'acc';
      default:
        return null;
    }
  }

  /// 上装、下装、外搭、鞋、包、配饰 的稳定顺序（与产品约定一致）。
  static int _categoryOrderKey(String category) {
    final int i = kGarmentCategories.indexOf(category);
    if (i < 0) {
      return 99;
    }
    return i;
  }

  static List<Garment> _sortByCategoryOrder(List<Garment> list) {
    list.sort(
      (Garment a, Garment b) => _categoryOrderKey(a.category).compareTo(
        _categoryOrderKey(b.category),
      ),
    );
    return list;
  }
}

/// [payload] 为内层 body，可放入 HTTP `{ "payload": ... }`。
class VirtualTryonBuildResult {
  const VirtualTryonBuildResult.success(Map<String, Object?> p)
    : payload = p,
      error = null;

  const VirtualTryonBuildResult.failure(String m)
    : payload = null,
      error = m;

  final Map<String, Object?>? payload;
  final String? error;

  bool get isSuccess => payload != null;
}
