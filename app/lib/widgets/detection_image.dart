import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../theme.dart';
import '../models/detection.dart';

/// Renders a Detection's photo from the server's photoUrl, with a plain
/// placeholder icon when there's no photo yet.
class DetectionImage extends StatelessWidget {
  final Detection? detection;
  final BoxFit fit;

  const DetectionImage({super.key, required this.detection, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    final d = detection;
    if (d == null || !d.hasPhoto) {
      return const Center(
        child: Icon(Icons.image_outlined, size: 40, color: AppColors.textSecondary),
      );
    }

    // Render serves over https; an old http:// link would just redirect.
    var url = d.photoUrl!;
    if (url.startsWith('http://') && url.contains('onrender.com')) {
      url = url.replaceFirst('http://', 'https://');
    }

    return CachedNetworkImage(
      imageUrl: url,
      fit: fit,
      placeholder: (c, u) => const Center(
        child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      errorWidget: (c, u, e) => const Center(
        child: Icon(Icons.broken_image_outlined, color: AppColors.textSecondary),
      ),
    );
  }
}
