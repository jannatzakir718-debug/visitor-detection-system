import 'package:flutter/material.dart';
import '../theme.dart';
import '../models/detection.dart';
import '../services/label_service.dart';

Color labelColor(String label) {
  switch (label) {
    case 'Friend':
      return const Color(0xFF3B82F6);
    case 'Family':
      return const Color(0xFF8B5CF6);
    case 'Delivery':
      return const Color(0xFFF59E0B);
    case 'Maintenance':
      return const Color(0xFF0D9488);
    case 'Stranger':
      return AppColors.danger;
    default:
      return AppColors.textSecondary;
  }
}

/// Shows the user's label for a visitor, or "Detected"/"Manual" if none yet.
class LabelChip extends StatelessWidget {
  final Detection detection;
  const LabelChip({super.key, required this.detection});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, String>>(
      valueListenable: LabelService().labels,
      builder: (context, map, _) {
        final label = map[detection.id];
        final text = label ?? (detection.isManual ? 'Manual' : 'Detected');
        final color = label != null
            ? labelColor(label)
            : (detection.isManual ? AppColors.textSecondary : AppColors.primaryDark);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(text,
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w600, color: color)),
        );
      },
    );
  }
}
