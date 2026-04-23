import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// 万相/主图落库前：长边限制 + JPEG，减轻上传与首下体积。
const int kGarmentMasterMaxLongEdge = 1600;
const int kGarmentMasterJpegQuality = 85;

/// 衣帽库网格列表缩略：长边上限（与 [memCacheWidth] 同量级略大以保证清晰）。
const int kGarmentListThumbMaxLongEdge = 400;
const int kGarmentListThumbJpegQuality = 80;

img.Image _resizeMaxLongEdge(img.Image src, int maxEdge) {
  final int w = src.width;
  final int h = src.height;
  if (w <= maxEdge && h <= maxEdge) {
    return src;
  }
  if (w >= h) {
    return img.copyResize(
      src,
      width: maxEdge,
      height: (h * maxEdge / w).round(),
      interpolation: img.Interpolation.linear,
    );
  }
  return img.copyResize(
    src,
    height: maxEdge,
    width: (w * maxEdge / h).round(),
    interpolation: img.Interpolation.linear,
  );
}

/// 将万相 PNG/JPEG 等压成 JPEG；解码失败返回 `null`，调用方应保留原图与原始 MIME。
Uint8List? tryCompressMasterToJpeg(
  Uint8List bytes, {
  int maxLongEdge = kGarmentMasterMaxLongEdge,
  int jpegQuality = kGarmentMasterJpegQuality,
}) {
  try {
    final img.Image? decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return null;
    }
    final img.Image resized = _resizeMaxLongEdge(decoded, maxLongEdge);
    return Uint8List.fromList(img.encodeJpg(resized, quality: jpegQuality));
  } catch (_) {
    return null;
  }
}

/// 由主图或原图生成列表用 JPEG 缩略。
Uint8List buildListThumbnailJpeg(
  Uint8List source, {
  int? maxLongEdge,
  int? quality,
}) {
  final int edge = maxLongEdge ?? kGarmentListThumbMaxLongEdge;
  final int q = quality ?? kGarmentListThumbJpegQuality;
  final img.Image? decoded = img.decodeImage(source);
  if (decoded == null) {
    return source;
  }
  final img.Image resized = _resizeMaxLongEdge(decoded, edge);
  return Uint8List.fromList(img.encodeJpg(resized, quality: q));
}
