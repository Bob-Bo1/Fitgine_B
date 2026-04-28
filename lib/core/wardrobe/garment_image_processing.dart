import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// 将 [src] 先铺到不透明白底再供 JPEG 使用，避免 `encodeJpg` 在透明/半透明区产生雪花与棋盘纹。
img.Image _flattenAlphaForJpeg(img.Image src) {
  if (!src.hasAlpha) {
    if (src.numChannels == 3) {
      return src;
    }
    return src.convert(numChannels: 3);
  }
  final img.Image dst = img.Image(
    width: src.width,
    height: src.height,
    numChannels: 3,
  );
  img.fill(dst, color: img.ColorUint8.rgb(255, 255, 255));
  img.compositeImage(dst, src, dstX: 0, dstY: 0);
  return dst;
}

/// 万相/主图落库前：长边限制 + JPEG，减轻上传与首下体积。
const int kGarmentMasterMaxLongEdge = 1600;
const int kGarmentMasterJpegQuality = 85;

/// 衣帽库网格列表缩略：长边上限（与列表 [memCacheWidth] 同量级略大，避免明显发糊）。
const int kGarmentListThumbMaxLongEdge = 560;
const int kGarmentListThumbJpegQuality = 80;

/// 按「有内容的像素」收紧边界：有透明通道时去透明边，否则去与左上像素同色的边（如白/灰底留白）。
img.Image _trimToContentOrBackground(img.Image src) {
  if (src.hasAlpha) {
    return img.trim(src, mode: img.TrimMode.transparent);
  }
  return img.trim(src, mode: img.TrimMode.topLeftColor);
}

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
    final img.Image opaque = _flattenAlphaForJpeg(decoded);
    final img.Image resized = _resizeMaxLongEdge(opaque, maxLongEdge);
    return Uint8List.fromList(img.encodeJpg(resized, quality: jpegQuality));
  } catch (_) {
    return null;
  }
}

/// 列表重处理前先缩小，避免大图在 isolate 里 trim/合成时耗时过长或 OOM。
const int kGarmentReprocessInputMaxLongEdge = 2000;

/// 由主图或原图生成列表用 JPEG 缩略。
Uint8List buildListThumbnailJpeg(
  Uint8List source, {
  int? maxLongEdge,
  int? quality,
}) {
  final int edge = maxLongEdge ?? kGarmentListThumbMaxLongEdge;
  final int q = quality ?? kGarmentListThumbJpegQuality;
  try {
    final img.Image? decoded = img.decodeImage(source);
    if (decoded == null) {
      return source;
    }
    // 先限输入尺寸，再裁边/铺底，降低内存与卡死风险（尤其误用原图作列表时）。
    final img.Image step0 = _resizeMaxLongEdge(
      decoded,
      kGarmentReprocessInputMaxLongEdge,
    );
    final img.Image tight = _trimToContentOrBackground(step0);
    final img.Image flat = _flattenAlphaForJpeg(tight);
    final img.Image resized = _resizeMaxLongEdge(flat, edge);
    return Uint8List.fromList(img.encodeJpg(resized, quality: q));
  } catch (_) {
    // 任一步失败时退回原 bytes，由 UI 用网络图或 [Image.memory] 兜底，避免转圈不结束。
    return source;
  }
}

/// 供 [compute] 使用：对任意来源字节再生成列表用缩略，含内容区裁边（衣帽库现网老缩略可即时变居中）。
Uint8List reprocessListDisplayThumbBytes(Uint8List source) {
  return buildListThumbnailJpeg(source);
}
