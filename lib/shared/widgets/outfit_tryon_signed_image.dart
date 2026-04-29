import 'dart:async' show unawaited;
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../core/cache/user_managed_cache.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/outfit_history_repository.dart';

/// 虚拟试穿图（bucket `outfit-tryon`）经签名 URL 加载。
class OutfitTryonSignedImage extends StatefulWidget {
  const OutfitTryonSignedImage({
    super.key,
    required this.storagePath,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.aspectRatio,
  });

  final String storagePath;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  /// 非空时用 [AspectRatio] 包裹。
  final double? aspectRatio;

  @override
  State<OutfitTryonSignedImage> createState() => _OutfitTryonSignedImageState();
}

class _OutfitTryonSignedImageState extends State<OutfitTryonSignedImage> {
  String? _url;
  File? _warmDiskFile;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_resolve());
  }

  @override
  void didUpdateWidget(OutfitTryonSignedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storagePath != widget.storagePath) {
      _url = null;
      _warmDiskFile = null;
      _error = null;
      _loading = true;
      unawaited(_resolve());
    }
  }

  Future<void> _resolve() async {
    final String p = widget.storagePath.trim();
    if (!SupabaseCredentials.isConfigured || p.isEmpty) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }
    final String cacheKey = FitgenieImageCache.cacheKeyOutfitTryonPath(p);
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
        unawaited(OutfitHistoryRepository().createSignedOutfitTryonUrl(p));
        return;
      }
    } catch (_) {
      // 走签名 URL。
    }

    try {
      final String signed =
          await OutfitHistoryRepository().createSignedOutfitTryonUrl(p);
      if (!mounted) {
        return;
      }
      setState(() {
        _url = signed;
        _warmDiskFile = null;
        _loading = false;
        _error = null;
      });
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

  @override
  Widget build(BuildContext context) {
    if (_error != null && _warmDiskFile == null && _url == null) {
      return _wrap(
        ColoredBox(
          color: AppTheme.gray2,
          child: Center(
            child: Icon(
                Icons.broken_image_outlined, color: Colors.grey.shade400),
          ),
        ),
      );
    }
    if (_warmDiskFile != null) {
      return _wrap(
        ColoredBox(
          color: AppTheme.gray2,
          child: SizedBox.expand(
            child: Image.file(
              _warmDiskFile!,
              fit: widget.fit,
              errorBuilder:
                  (BuildContext context, Object error, StackTrace? stackTrace) {
                return Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: Colors.grey.shade400,
                  ),
                );
              },
            ),
          ),
        ),
      );
    }
    if (_loading || _url == null) {
      final Widget inner = ColoredBox(
        color: AppTheme.gray2,
        child: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppTheme.brand,
            ),
          ),
        ),
      );
      return _wrap(inner);
    }
    final Widget img = ColoredBox(
      color: AppTheme.gray2,
      child: SizedBox.expand(
        child: CachedNetworkImage(
          imageUrl: _url!,
          cacheKey: FitgenieImageCache.cacheKeyOutfitTryonPath(widget.storagePath),
          fit: widget.fit,
          cacheManager: FitgenieImageCache.manager,
          fadeInDuration: Duration.zero,
          fadeOutDuration: Duration.zero,
          placeholder: (_, _) => Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppTheme.brand,
              ),
            ),
          ),
          errorWidget: (_, _, _) => Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: Colors.grey.shade400,
            ),
          ),
        ),
      ),
    );
    return _wrap(img);
  }

  Widget _wrap(Widget child) {
    Widget out = child;
    if (widget.aspectRatio != null) {
      out = AspectRatio(aspectRatio: widget.aspectRatio!, child: out);
    }
    if (widget.borderRadius != null) {
      out = ClipRRect(borderRadius: widget.borderRadius!, child: out);
    }
    return out;
  }
}
