import 'package:flutter/material.dart';

import '../../core/supabase/supabase_credentials.dart';
import '../../data/repositories/garment_repository.dart';

/// Loads a private Storage object via a time-limited signed URL.
class GarmentSignedImage extends StatefulWidget {
  const GarmentSignedImage({
    super.key,
    required this.imagePath,
    this.fit = BoxFit.cover,
    this.borderRadius,
  });

  final String? imagePath;
  final BoxFit fit;
  final BorderRadius? borderRadius;

  @override
  State<GarmentSignedImage> createState() => _GarmentSignedImageState();
}

class _GarmentSignedImageState extends State<GarmentSignedImage> {
  String? _url;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(GarmentSignedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imagePath != widget.imagePath) {
      _url = null;
      _error = null;
      _loading = true;
      _resolve();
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
    final Widget image = Image.network(
      _url!,
      fit: widget.fit,
      gaplessPlayback: true,
      // ignore: unnecessary_underscores
      errorBuilder: (BuildContext _, Object __, StackTrace? ___) => Center(
        child: Icon(
          Icons.broken_image_outlined,
          color: Colors.grey.shade400,
          size: 40,
        ),
      ),
    );
    if (widget.borderRadius != null) {
      return ClipRRect(
        borderRadius: widget.borderRadius!,
        child: image,
      );
    }
    return image;
  }
}
