import 'package:flutter/material.dart';
import '../services/notification_service.dart';
import '../widgets/notification_popup.dart';
import 'home_screen.dart';
import 'history_screen.dart';
import 'settings_screen.dart';
import 'photo_detail_screen.dart';
import '../models/detection.dart';

/// Bottom-nav shell (Home / History / Settings) plus the overlay that
/// shows the "Visitor Detected" popup on top of whatever tab is open.
///
/// The popup is triggered by a real push notification from our own
/// server (see visitor_server/), delivered via Firebase Cloud Messaging —
/// free, no card needed. While the app is in the background or fully
/// closed, Android shows the system notification automatically; this
/// foreground listener is just for the in-app popup when the app is
/// already open.
class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;
  Detection? _activeAlert;

  late final List<Widget> _pages = [
    HomeScreen(onViewAll: () => setState(() => _index = 1)),
    const HistoryScreen(),
    const SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    NotificationService().onForegroundAlert = (title, body, photoUrl, confidence, detectionId) {
      if (!mounted) return;
      setState(() {
        _activeAlert = Detection(
          id: detectionId ?? 'latest',
          photoUrl: photoUrl,
          timestamp: DateTime.now(),
          confidence: confidence ?? 0,
          isManual: false,
          deviceId: 'esp32-cam',
        );
      });
    };
  }

  void _dismissAlert() => setState(() => _activeAlert = null);

  void _viewAlert() {
    final detection = _activeAlert;
    _dismissAlert();
    if (detection == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PhotoDetailScreen(detection: detection)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Scaffold(
          body: IndexedStack(index: _index, children: _pages),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _index,
            onTap: (i) => setState(() => _index = i),
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'Home'),
              BottomNavigationBarItem(icon: Icon(Icons.history), label: 'History'),
              BottomNavigationBarItem(icon: Icon(Icons.settings_outlined), label: 'Settings'),
            ],
          ),
        ),
        if (_activeAlert != null)
          NotificationPopup(
            title: 'Visitor Detected',
            subtitle: 'A person was detected.',
            detection: _activeAlert,
            onDismiss: _dismissAlert,
            onView: _viewAlert,
          ),
      ],
    );
  }
}
