import 'dart:async' show unawaited;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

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
    try {
      final String signed =
          await OutfitHistoryRepository().createSignedOutfitTryonUrl(p);
      if (!mounted) {
        return;
      }
      setState(() {
        _url = signed;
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
    if (_error != null) {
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
