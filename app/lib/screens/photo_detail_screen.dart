import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../theme.dart';
import '../models/detection.dart';
import '../services/api_service.dart';
import '../widgets/detection_image.dart';
import '../widgets/label_chip.dart';
import '../services/label_service.dart';

/// Screen 5 of the mockup: full photo, detected badge, save/delete.
class PhotoDetailScreen extends StatefulWidget {
  final Detection detection;
  const PhotoDetailScreen({super.key, required this.detection});

  @override
  State<PhotoDetailScreen> createState() => _PhotoDetailScreenState();
}

class _PhotoDetailScreenState extends State<PhotoDetailScreen> {
  bool _saving = false;

  Future<void> _saveToPhone() async {
    setState(() => _saving = true);
    try {
      // Android 10+ can save to the gallery without any permission, so we
      // only ask for storage access for older devices and ignore the answer.
      try {
        await Permission.storage.request();
      } catch (_) {}
      final d = widget.detection;
      if (d.photoUrl == null || d.photoUrl!.isEmpty) {
        _showSnack('No photo to save.');
        return;
      }
      var url = d.photoUrl!;
      if (url.startsWith('http://') && url.contains('onrender.com')) {
        url = url.replaceFirst('http://', 'https://');
      }
      final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 60));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
        _showSnack('Could not download the photo.');
        return;
      }
      final result = await ImageGallerySaverPlus.saveImage(
          Uint8List.fromList(res.bodyBytes),
          quality: 100,
          name: 'visitor_${d.id}');
      final saved = result is Map && (result['isSuccess'] == true);
      _showSnack(saved
          ? 'Saved to your photos.'
          : 'Could not save the photo. Details: $result');
    } catch (e) {
      _showSnack('Could not save the photo. Details: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    await ApiService().deleteDetection(widget.detection.id);
    if (mounted) Navigator.of(context).pop();
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.detection;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Photo Detail'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline, color: AppColors.danger),
            onPressed: _delete,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: double.infinity,
                    color: AppColors.placeholder,
                    child: DetectionImage(detection: d),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text('DETECTED',
                    style: TextStyle(
                        color: AppColors.primaryDark, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<Map<String, String>>(
                valueListenable: LabelService().labels,
                builder: (context, map, _) => Text(
                  map[d.id] != null ? 'Visitor · ${map[d.id]}' : 'Visitor',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                DateFormat('EEEE, MMM d, yyyy h:mm a').format(d.timestamp),
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              const Text('WHO IS THIS?',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.5)),
              const SizedBox(height: 8),
              ValueListenableBuilder<Map<String, String>>(
                valueListenable: LabelService().labels,
                builder: (context, map, _) {
                  final current = map[d.id];
                  return Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final o in LabelService.options)
                        ChoiceChip(
                          label: Text(o),
                          selected: current == o,
                          selectedColor: labelColor(o).withOpacity(0.18),
                          onSelected: (sel) =>
                              LabelService().setLabel(d.id, sel ? o : null),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _saving ? null : _saveToPhone,
                icon: _saving
                    ? const SizedBox(
                        width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.download_outlined, size: 18),
                label: Text(_saving ? 'Saving...' : 'Save to Phone'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
