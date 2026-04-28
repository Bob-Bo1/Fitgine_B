import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/cache/user_managed_cache.dart';
import '../../core/wardrobe/garment_image_processing.dart';
import '../../core/wardrobe/garment_list_thumb_reprocess_cache.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../data/repositories/garment_repository.dart';

/// Loads a private Storage object via a time-limited signed URL, with
/// [createSignedImageUrl] memory cache + [CachedNetworkImage] disk cache.
class GarmentSignedImage extends StatefulWidget {
  const GarmentSignedImage({
    super.key,
    required this.imagePath,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.borderRadius,
    /// 列表缩略等场景建议约 300–600（依网格与 DPR 调整），减少解码像素与内存占用。
    this.memCacheWidth,
    /// 详情小预览可设 [FilterQuality.low]；全屏查看用 [FilterQuality.high]。
    this.filterQuality = FilterQuality.medium,
    /// 为 true 时在本地对缩略去透明边 / 与左上同色的白底边，使网格内衣物视觉居中（需一次异步解码）。
    this.contentTrim = false,
    /// 有宽无高时（如 [SingleChildScrollView] 里按宽完整展示主图）传入可用宽度，配合 [BoxFit.contain] 实现高度随图比例自适应。
    this.layoutWidth,
  });

  final String? imagePath;
  final BoxFit fit;
  final Alignment alignment;
  final BorderRadius? borderRadius;
  final int? memCacheWidth;
  final FilterQuality filterQuality;
  final bool contentTrim;
  final double? layoutWidth;

  @override
  State<GarmentSignedImage> createState() => _GarmentSignedImageState();
}

class _GarmentSignedImageState extends State<GarmentSignedImage> {
  String? _url;
  bool _loading = true;
  Object? _error;
  Uint8List? _reprocessed;
  bool _reprocessFailed = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(GarmentSignedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imagePath != widget.imagePath ||
        oldWidget.contentTrim != widget.contentTrim ||
        oldWidget.layoutWidth != widget.layoutWidth) {
      _url = null;
      _error = null;
      _loading = true;
      _reprocessed = null;
      _reprocessFailed = false;
      _resolve();
    }
  }

  static const Duration _kReprocessTimeout = Duration(seconds: 25);

  Future<void> _loadReprocess(String storageKey) async {
    final String? u = _url;
    if (u == null || u.isEmpty) {
      return;
    }
    final Uint8List? memHit = GarmentListThumbReprocessCache.get(storageKey);
    if (memHit != null) {
      if (mounted) {
        setState(() {
          if (widget.imagePath?.trim() == storageKey) {
            _reprocessed = memHit;
            _reprocessFailed = false;
          }
        });
      }
      return;
    }
    try {
      final file = await FitgenieImageCache.manager
          .getSingleFile(u, key: _diskCacheKeyForPath(storageKey))
          .timeout(_kReprocessTimeout);
      final Uint8List raw = await file.readAsBytes();
      if (!mounted || widget.imagePath?.trim() != storageKey) {
        return;
      }
      final Uint8List out = await compute(reprocessListDisplayThumbBytes, raw)
          .timeout(_kReprocessTimeout);
      if (!mounted || widget.imagePath?.trim() != storageKey) {
        return;
      }
      GarmentListThumbReprocessCache.put(storageKey, out);
      setState(() {
        _reprocessed = out;
        _reprocessFailed = false;
      });
    } on TimeoutException {
      if (mounted) {
        setState(() {
          if (widget.imagePath?.trim() == storageKey) {
            _reprocessFailed = true;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (widget.imagePath?.trim() == storageKey) {
            _reprocessFailed = true;
          }
        });
      }
    }
  }

  Future<void> _resolve() async {
    final String? p = widget.imagePath?.trim();
    if (!SupabaseCredentials.isConfigured || p == null || p.isEmpty) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }
    try {
      final String signed =
          await GarmentRepository().createSignedImageUrl(p);
      if (!mounted) {
        return;
      }
      final bool trim = widget.contentTrim;
      final Uint8List? fromMem =
          trim ? GarmentListThumbReprocessCache.get(p) : null;
      setState(() {
        _url = signed;
        _loading = false;
        _error = null;
        if (fromMem != null) {
          _reprocessed = fromMem;
          _reprocessFailed = false;
        } else {
          _reprocessed = null;
          _reprocessFailed = false;
        }
      });
      if (trim && fromMem == null) {
        unawaited(_loadReprocess(p));
      }
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  static String _diskCacheKeyForPath(String storagePath) {
    return FitgenieImageCache.cacheKeyGarmentImagePath(storagePath);
  }

  Widget _buildNetworkImage() {
    final String? p = widget.imagePath?.trim();
    final String? cacheKey =
        (p != null && p.isNotEmpty) ? _diskCacheKeyForPath(p) : null;
    final int? w = widget.memCacheWidth;
    // contentTrim 重处理失败时：仅保留内存侧 decode 尺寸，不强制二次磁盘重采样，避免部分机型/版本卡在占位转圈。
    final bool setDisk = !widget.contentTrim || !_reprocessFailed;
    final int? diskW = w != null && setDisk ? w : null;
    final int? diskH = w == null
        ? null
        : (setDisk ? (w * 1.15).round() : null);
    return CachedNetworkImage(
      imageUrl: _url!,
      cacheKey: cacheKey,
      width: widget.layoutWidth,
      fit: widget.fit,
      alignment: widget.alignment,
      filterQuality: widget.filterQuality,
      memCacheWidth: w,
      memCacheHeight: w,
      maxWidthDiskCache: diskW,
      maxHeightDiskCache: diskH,
      cacheManager: FitgenieImageCache.manager,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      placeholder: (BuildContext context, String s) {
        return const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
      errorWidget: (BuildContext c, String s, Object e) {
        return Center(
          child: Icon(
            Icons.broken_image_outlined,
            color: Colors.grey.shade400,
            size: 40,
          ),
        );
      },
    );
  }

  Widget _buildMemoryImage(Uint8List bytes) {
    final int? w = widget.memCacheWidth;
    return Image.memory(
      bytes,
      width: widget.layoutWidth,
      fit: widget.fit,
      alignment: widget.alignment,
      filterQuality: widget.filterQuality,
      gaplessPlayback: true,
      cacheWidth: w,
      cacheHeight: w,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_error != null || _url == null) {
      return Center(
        child: Icon(
          Icons.broken_image_outlined,
          color: Colors.grey.shade400,
          size: 40,
        ),
      );
    }
    if (widget.contentTrim) {
      if (_reprocessFailed) {
        final Widget net = _buildNetworkImage();
        if (widget.borderRadius != null) {
          return ClipRRect(
            borderRadius: widget.borderRadius!,
            child: net,
          );
        }
        return net;
      }
      final Uint8List? b = _reprocessed;
      if (b == null) {
        return const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
      final Widget mem = _buildMemoryImage(b);
      if (widget.borderRadius != null) {
        return ClipRRect(
          borderRadius: widget.borderRadius!,
          child: mem,
        );
      }
      return mem;
    }
    final Widget image = _buildNetworkImage();
    if (widget.borderRadius != null) {
      return ClipRRect(
        borderRadius: widget.borderRadius!,
        child: image,
      );
    }
    return image;
  }
}
