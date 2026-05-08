import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../core/cache/user_managed_cache.dart';
import '../../core/theme/app_theme.dart';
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
    /// 为 true 时在本地对缩略去透明边 / 与左上同色的白底边，使衣物在各列表/卡片中视觉更饱满（需一次异步解码）。
    this.contentTrim = true,
    /// 有宽无高时（如 [SingleChildScrollView] 里按宽完整展示主图）传入可用宽度，配合 [BoxFit.contain] 实现高度随图比例自适应。
    this.layoutWidth,
    /// 为 true 时加载过程用静态灰底占位，不出现转圈（衣帽库网格等密集列表）。
    this.quietPlaceholder = false,
  });

  final String? imagePath;
  final BoxFit fit;
  final Alignment alignment;
  final BorderRadius? borderRadius;
  final int? memCacheWidth;
  final FilterQuality filterQuality;
  final bool contentTrim;
  final double? layoutWidth;
  final bool quietPlaceholder;

  @override
  State<GarmentSignedImage> createState() => _GarmentSignedImageState();
}

class _GarmentSignedImageState extends State<GarmentSignedImage> {
  String? _url;
  File? _warmDiskFile;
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
      _warmDiskFile = null;
      _error = null;
      _loading = true;
      _reprocessed = null;
      _reprocessFailed = false;
      _resolve();
    }
  }

  static const Duration _kReprocessTimeout = Duration(seconds: 25);

  Future<void> _loadReprocess(String storageKey) async {
    final Uint8List? memHit = GarmentListThumbReprocessCache.get(storageKey);
    if (memHit != null) {
      if (mounted) {
        setState(() {
          if (widget.imagePath?.trim() == storageKey) {
            _reprocessed = memHit;
            _reprocessFailed = false;
            _warmDiskFile = null;
          }
        });
      }
      return;
    }
    try {
      // 先尝试直接从缓存获取文件，不需要签名 URL
      File? file;
      final String? u = _url;
      if (u != null && u.isNotEmpty) {
        file = await FitgenieImageCache.manager
            .getSingleFile(u, key: _diskCacheKeyForPath(storageKey))
            .timeout(_kReprocessTimeout);
      } else {
        // 如果没有签名 URL，直接尝试从缓存键获取
        final FileInfo? cached =
            await FitgenieImageCache.manager.getFileFromCache(
          _diskCacheKeyForPath(storageKey),
        );
        if (cached == null || !cached.file.existsSync()) {
          return;
        }
        file = cached.file;
      }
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
        _warmDiskFile = null;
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
    final String cacheKey = _diskCacheKeyForPath(p);

    // 先检查内存缓存中是否有已处理的图片
    if (widget.contentTrim) {
      final Uint8List? fromMem = GarmentListThumbReprocessCache.get(p);
      if (fromMem != null) {
        setState(() {
          _reprocessed = fromMem;
          _reprocessFailed = false;
          _loading = false;
          _error = null;
        });
        // 继续获取签名 URL，不要提前返回
      }
    }

    // 磁盘已有缩略/原图时立即展示，不必等 Storage 签名（冷启动时签名是主要卡顿来源）。
    if (!widget.contentTrim) {
      try {
        final FileInfo? warm =
            await FitgenieImageCache.manager.getFileFromCache(cacheKey);
        if (!mounted) {
          return;
        }
        if (warm != null && warm.file.existsSync()) {
          setState(() {
            _warmDiskFile = warm.file;
            _loading = false;
            _error = null;
          });
          // 继续获取签名 URL，不要提前返回
        }
      } catch (_) {
        // 走下方签名 URL 路径。
      }
    } else {
      // 当 contentTrim 为 true 时，也先检查磁盘缓存并立即启动处理
      try {
        final FileInfo? warm =
            await FitgenieImageCache.manager.getFileFromCache(cacheKey);
        if (!mounted) {
          return;
        }
        if (warm != null && warm.file.existsSync()) {
          // 缓存存在，先设置磁盘文件以便可以先显示原始图片
          setState(() {
            _warmDiskFile = warm.file;
            _loading = false;
            _error = null;
          });
          // 同时开始异步处理裁剪
          unawaited(_loadReprocess(p));
          // 继续获取签名 URL，不要提前返回
        }
      } catch (_) {
        // 继续下方签名 URL 路径。
      }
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
        // 只在有内存缓存时清空磁盘文件
        if (fromMem != null) {
          _warmDiskFile = null;
        }
        if (fromMem != null) {
          _reprocessed = fromMem;
          _reprocessFailed = false;
        } else if (_reprocessed == null) {
          _reprocessed = null;
          _reprocessFailed = false;
        }
        // 如果还在加载状态，现在完成加载
        if (_loading) {
          _loading = false;
        }
        _error = null;
      });
      if (trim && fromMem == null && _reprocessed == null) {
        unawaited(_loadReprocess(p));
      }
    } catch (e) {
      if (!mounted) {
        return;
      }
      // 如果已经有缓存文件，就不要覆盖为错误状态
      if (_warmDiskFile == null && _reprocessed == null) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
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
        if (widget.quietPlaceholder) {
          return const ColoredBox(color: AppTheme.gray3);
        }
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

  Widget _buildDiskImageFile() {
    final int? w = widget.memCacheWidth;
    final Widget img = Image.file(
      _warmDiskFile!,
      width: widget.layoutWidth,
      fit: widget.fit,
      alignment: widget.alignment,
      filterQuality: widget.filterQuality,
      gaplessPlayback: true,
      cacheWidth: w,
      cacheHeight: w,
      errorBuilder:
          (BuildContext context, Object error, StackTrace? stackTrace) {
        return Center(
          child: Icon(
            Icons.broken_image_outlined,
            color: Colors.grey.shade400,
            size: 40,
          ),
        );
      },
    );
    if (widget.borderRadius != null) {
      return ClipRRect(
        borderRadius: widget.borderRadius!,
        child: img,
      );
    }
    return img;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      if (widget.quietPlaceholder) {
        return const ColoredBox(color: AppTheme.gray3);
      }
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_error != null && _warmDiskFile == null) {
      return Center(
        child: Icon(
          Icons.broken_image_outlined,
          color: Colors.grey.shade400,
          size: 40,
        ),
      );
    }
    if (_warmDiskFile != null) {
      // 如果有磁盘缓存文件，优先显示（无论是 contentTrim 还是不 contentTrim
      if (!widget.contentTrim) {
        return _buildDiskImageFile();
      }
      // contentTrim 的情况下，如果还在处理，先显示原始图片
      final Uint8List? b = _reprocessed;
      if (b == null) {
        return _buildDiskImageFile();
      }
    }
    if (_url == null) {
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
        if (widget.quietPlaceholder) {
          return const ColoredBox(color: AppTheme.gray3);
        }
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
