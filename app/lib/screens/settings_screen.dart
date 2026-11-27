import 'package:flutter/material.dart';
import '../theme.dart';
import '../services/device_service.dart';
import '../services/api_service.dart';

/// Screen 6 of the mockup: device IP, test connection, status.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _device = DeviceService();
  final _api = ApiService();
  final _ipController = TextEditingController();
  final _serverUrlController = TextEditingController();
  final _apiKeyController = TextEditingController();
  bool _testing = false;
  bool? _online;
  bool _testingServer = false;
  bool? _serverOnline;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ip = await _device.getDeviceIp();
    if (ip != null) _ipController.text = ip;
    final serverUrl = await _api.getServerUrl();
    if (serverUrl != null) _serverUrlController.text = serverUrl;
    final apiKey = await _api.getApiKey();
    if (apiKey != null) _apiKeyController.text = apiKey;
  }

  Future<void> _testConnection() async {
    final ip = _ipController.text.trim();
    if (ip.isEmpty) return;
    setState(() => _testing = true);
    await _device.setDeviceIp(ip);
    final ok = await _device.testConnection(ip);
    setState(() {
      _testing = false;
      _online = ok;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Device is reachable.' : 'Could not reach device.')),
    );
  }

  Future<void> _testServerConnection() async {
    final url = _serverUrlController.text.trim();
    if (url.isEmpty) return;
    setState(() => _testingServer = true);
    await _api.setServerUrl(url);
    await _api.setApiKey(_apiKeyController.text.trim());
    final ok = await _api.testConnection();
    setState(() {
      _testingServer = false;
      _serverOnline = ok;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Server is reachable.' : 'Could not reach server.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Settings', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                CircleAvatar(
                  backgroundColor: AppColors.primary,
                  radius: 16,
                  child: const Icon(Icons.person_outline, color: Colors.white, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.cloud_outlined, color: AppColors.textPrimary),
                        const SizedBox(width: 10),
                        const Text('Server', style: TextStyle(fontWeight: FontWeight.w600)),
                        const Spacer(),
                        Icon(
                          _serverOnline == true ? Icons.wifi : Icons.wifi_off,
                          size: 18,
                          color: _serverOnline == true ? AppColors.primary : AppColors.textSecondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text('Server URL',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _serverUrlController,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(
                        hintText: 'https://your-app.onrender.com',
                        filled: true,
                        fillColor: AppColors.background,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('API Key',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _apiKeyController,
                      obscureText: true,
                      decoration: InputDecoration(
                        hintText: 'matches API_KEY on the server',
                        filled: true,
                        fillColor: AppColors.background,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _testingServer ? null : _testServerConnection,
                      icon: _testingServer
                          ? const SizedBox(
                              width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.wifi, size: 18),
                      label: Text(_testingServer ? 'Testing...' : 'Test Connection'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.videocam_outlined, color: AppColors.textPrimary),
                        const SizedBox(width: 10),
                        const Text('ESP32 Camera', style: TextStyle(fontWeight: FontWeight.w600)),
                        const Spacer(),
                        Icon(
                          _online == true ? Icons.wifi : Icons.wifi_off,
                          size: 18,
                          color: _online == true ? AppColors.primary : AppColors.textSecondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text('Device IP Address',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _ipController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: '192.168.1.45',
                        filled: true,
                        fillColor: AppColors.background,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        suffixIcon: const Icon(Icons.copy, size: 18),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text('Local WiFi IP address of ESP32-CAM unit',
                        style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _testing ? null : _testConnection,
                      icon: _testing
                          ? const SizedBox(
                              width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.wifi, size: 18),
                      label: Text(_testing ? 'Testing...' : 'Test Connection'),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.memory, size: 18, color: AppColors.textSecondary),
                            SizedBox(width: 8),
                            Text('Device Status', style: TextStyle(fontWeight: FontWeight.w600)),
                          ],
                        ),
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: _online == true ? AppColors.primary : AppColors.textSecondary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(_online == true ? 'Online' : 'Offline',
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                          ],
                        ),
                      ],
                    ),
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
