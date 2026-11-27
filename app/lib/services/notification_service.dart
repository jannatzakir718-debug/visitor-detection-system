import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Subscribes to the "detections" FCM topic. Our own server (see
/// visitor_server/) publishes to it directly via firebase-admin whenever
/// the ESP32 posts a new detection — no Cloud Functions/Blaze involved.
///
/// While the app is backgrounded or fully closed, Android shows the
/// system notification automatically (FCM does this itself for any
/// message that has a `notification` payload, no code needed here). The
/// listener below is only for showing the custom in-app popup when the
/// app happens to already be open.
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final _localNotifications = FlutterLocalNotificationsPlugin();
  final _topic = 'detections';

  /// Fired with (title, body, photoUrl, confidence, detectionId) whenever a
  /// foreground push arrives, so the UI can show the "Visitor Detected"
  /// popup from the mockup.
  void Function(String title, String body, String? photoUrl, double? confidence, String? detectionId)?
      onForegroundAlert;

  Future<void> init() async {
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);
    await messaging.subscribeToTopic(_topic);

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _localNotifications.initialize(initSettings);

    FirebaseMessaging.onMessage.listen((message) {
      final title = message.notification?.title ?? 'Visitor Detected';
      final body = message.notification?.body ?? 'A person was detected.';
      final photoUrl = message.data['photoUrl'];
      final confidence = double.tryParse(message.data['confidence'] ?? '');
      final detectionId = message.data['detectionId'];
      onForegroundAlert?.call(title, body, photoUrl, confidence, detectionId);
      _showLocalNotification(title, body);
    });
  }

  Future<void> _showLocalNotification(String title, String body) async {
    const androidDetails = AndroidNotificationDetails(
      'detections_channel',
      'Visitor Detections',
      channelDescription: 'Alerts when the camera detects a person',
      importance: Importance.high,
      priority: Priority.high,
    );
    const details = NotificationDetails(android: androidDetails);
    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      details,
    );
  }
}
