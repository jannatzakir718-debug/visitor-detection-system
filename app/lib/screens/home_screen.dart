import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme.dart';
import '../models/detection.dart';
import '../services/api_service.dart';
import '../widgets/detection_image.dart';
import '../widgets/label_chip.dart';
import '../services/label_service.dart';
import 'photo_detail_screen.dart';

/// Dashboard first page: camera status, latest photo, stats, recent and
/// today's visitors, plus the monitoring switch and Take Photo Now.
class HomeScreen extends StatefulWidget {
  /// Called when the user taps "View All" (switches to the History tab).
  final VoidCallback? onViewAll;
  const HomeScreen({super.key, this.onViewAll});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _api = ApiService();

  late Stream<List<Detection>> _detections = _api.watchDetections(limit: 60);

  bool _monitoring = true;
  bool _connected = false;
  bool _busy = false;
  bool _togglePending = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refreshStatus();
    // Camera status comes from the server, so it works from anywhere.
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refreshStatus());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refreshStatus() async {
    final status = await _api.getDeviceStatus();
    if (!mounted) return;
    setState(() {
      if (status == null) {
        _connected = false;
        return;
      }
      _connected = status['online'] == true;
      // Don't flip the switch back while our own change is still in flight.
      if (!_togglePending) _monitoring = status['monitoring'] == true;
    });
  }

  void _refreshAll() {
    setState(() => _detections = _api.watchDetections(limit: 60));
    _refreshStatus();
  }

  Future<void> _setMonitoring(bool value) async {
    setState(() {
      _monitoring = value;
      _togglePending = true;
    });
    final ok = await _api.setMonitoring(value);
    if (!mounted) return;
    setState(() => _togglePending = false);
    if (!ok) {
      setState(() => _monitoring = !value);
      _showSnack('Could not reach the server. Check the API key in Settings.');
    } else if (!_connected) {
      _showSnack('Saved. The camera will pick it up when it is back online.');
    }
  }

  Future<void> _takePhotoNow() async {
    setState(() => _busy = true);
    final ok = await _api.requestCapture();
    if (!mounted) return;
    setState(() => _busy = false);
    _showSnack(ok
        ? 'Photo requested. It should appear within about 15 seconds.'
        : 'Could not reach the server. Check the API key in Settings.');
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _open(Detection d) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PhotoDetailScreen(detection: d)),
    );
  }

  static bool _isToday(DateTime t) {
    final n = DateTime.now();
    return t.year == n.year && t.month == n.month && t.day == n.day;
  }

  static String _when(DateTime t) {
    if (_isToday(t)) return 'Today, ${DateFormat('h:mm a').format(t)}';
    return DateFormat('d MMM yyyy, h:mm a').format(t);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: StreamBuilder<List<Detection>>(
        stream: _detections,
        builder: (context, snap) {
          final all = snap.data ?? const <Detection>[]; // newest first
          final loading = !snap.hasData;
          final latest = all.isNotEmpty ? all.first : null;
          final today = all.where((d) => _isToday(d.timestamp)).toList();
          final manualToday = today.where((d) => d.isManual).length;

          return LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 820;
              final hero = _HeroCard(
                latest: latest,
                loading: loading,
                when: latest == null ? '' : _when(latest.timestamp),
                onTap: latest == null ? null : () => _open(latest),
              );
              final recent = _RecentCard(
                items: all.take(3).toList(),
                when: _when,
                onTap: _open,
              );

              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Header(connected: _connected),
                    const SizedBox(height: 16),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: hero),
                          const SizedBox(width: 16),
                          Expanded(flex: 2, child: recent),
                        ],
                      )
                    else ...[
                      hero,
                      const SizedBox(height: 16),
                      recent,
                    ],
                    const SizedBox(height: 16),
                    ValueListenableBuilder<Map<String, String>>(
                      valueListenable: LabelService().labels,
                      builder: (context, labelMap, _) {
                        final deliveriesToday = today
                            .where((d) => labelMap[d.id] == 'Delivery')
                            .length;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _StatCard(
                                icon: Icons.people_alt_outlined,
                                color: const Color(0xFF3B82F6),
                                label: "Today's Visitors",
                                value: '${today.length}',
                                sub: '${today.length - manualToday} detected',
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _StatCard(
                                icon: Icons.inventory_2_outlined,
                                color: const Color(0xFFF59E0B),
                                label: 'Deliveries',
                                value: '$deliveriesToday',
                                sub: 'labelled today',
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _StatCard(
                                icon: Icons.access_time,
                                color: const Color(0xFF6366F1),
                                label: 'Last Activity',
                                value: latest == null
                                    ? '—'
                                    : DateFormat('h:mm a').format(latest.timestamp),
                                sub: latest == null
                                    ? 'no activity yet'
                                    : (labelMap[latest.id] ??
                                        (latest.isManual
                                            ? 'Manual photo'
                                            : 'Person detected')),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Today's Visitors",
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        TextButton(
                          onPressed: widget.onViewAll,
                          child: const Text('View All'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    _TodayStrip(items: today.take(12).toList(), onTap: _open),
                    const SizedBox(height: 20),
                    _ControlsCard(
                      monitoring: _monitoring,
                      busy: _busy,
                      onMonitoring: _setMonitoring,
                      onRefresh: _refreshAll,
                      onTakePhoto: _takePhotoNow,
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final bool connected;
  const _Header({required this.connected});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Text('Visitor Detector',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: (connected ? AppColors.primary : AppColors.textSecondary)
                .withOpacity(0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: connected ? AppColors.primary : AppColors.textSecondary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                connected ? 'CAMERA ONLINE' : 'CAMERA OFFLINE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: connected ? AppColors.primaryDark : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  final Detection? latest;
  final bool loading;
  final String when;
  final VoidCallback? onTap;
  const _HeroCard({
    required this.latest,
    required this.loading,
    required this.when,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(
          aspectRatio: 16 / 10,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(
                color: AppColors.placeholder,
                child: loading
                    ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                    : DetectionImage(detection: latest),
              ),
              if (latest != null) ...[
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 24, 14, 12),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black54],
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Latest visitor · $when',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 13),
                          ),
                        ),
                        const Icon(Icons.fullscreen, color: Colors.white),
                      ],
                    ),
                  ),
                ),
              ],
              if (!loading && latest == null)
                const Center(
                  child: Text('No photo yet',
                      style: TextStyle(color: AppColors.textSecondary)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  final List<Detection> items;
  final String Function(DateTime) when;
  final void Function(Detection) onTap;
  const _RecentCard({required this.items, required this.when, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Recent Visitors',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Center(
                  child: Text('No visitors yet',
                      style: TextStyle(color: AppColors.textSecondary)),
                ),
              )
            else
              for (final d in items)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onTap(d),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 56,
                            height: 56,
                            child: Container(
                              color: AppColors.placeholder,
                              child: DetectionImage(detection: d),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Visitor',
                                  style: TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(when(d.timestamp),
                                  style: const TextStyle(
                                      color: AppColors.textSecondary, fontSize: 12)),
                            ],
                          ),
                        ),
                        LabelChip(detection: d),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String sub;
  const _StatCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.sub,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(height: 10),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 2),
            Text(sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}

class _TodayStrip extends StatelessWidget {
  final List<Detection> items;
  final void Function(Detection) onTap;
  const _TodayStrip({required this.items, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: Text('No visitors yet today',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
        ),
      );
    }
    return SizedBox(
      height: 168,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final d = items[i];
          return GestureDetector(
            onTap: () => onTap(d),
            child: SizedBox(
              width: 140,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 100,
                      width: 140,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(
                            color: AppColors.placeholder,
                            child: DetectionImage(detection: d),
                          ),
                          Positioned(
                            left: 8,
                            top: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                DateFormat('h:mm a').format(d.timestamp),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('Visitor',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Align(alignment: Alignment.centerLeft, child: LabelChip(detection: d)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ControlsCard extends StatelessWidget {
  final bool monitoring;
  final bool busy;
  final ValueChanged<bool> onMonitoring;
  final VoidCallback onRefresh;
  final VoidCallback onTakePhoto;
  const _ControlsCard({
    required this.monitoring,
    required this.busy,
    required this.onMonitoring,
    required this.onRefresh,
    required this.onTakePhoto,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.sensors, size: 18, color: AppColors.textSecondary),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Monitoring',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                          monitoring ? 'Detection is on' : 'Detection is off',
                          style: const TextStyle(
                              color: AppColors.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                ),
                Switch(value: monitoring, onChanged: onMonitoring),
              ],
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Refresh'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: busy ? null : onTakePhoto,
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.camera_alt_outlined, size: 18),
              label: Text(busy ? 'Requesting...' : 'Take Photo Now'),
            ),
          ],
        ),
      ),
    );
  }
}
