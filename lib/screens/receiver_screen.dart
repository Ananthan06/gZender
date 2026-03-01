import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/file_transfer_service.dart';

/// Screen for receiving files from another device
class ReceiverScreen extends StatefulWidget {
  const ReceiverScreen({super.key});

  @override
  State<ReceiverScreen> createState() => _ReceiverScreenState();
}

class _ReceiverScreenState extends State<ReceiverScreen> {
  final _service = FileTransferService();

  String? _ipAddress;
  bool _isServerRunning = false;
  bool _isReceiving = false;
  double _progress = 0.0;
  String? _errorMessage;
  String? _receivedFilePath;

  @override
  void initState() {
    super.initState();
    _startServer();
  }

  @override
  void dispose() {
    _service.stopServer();
    super.dispose();
  }

  Future<void> _startServer() async {
    try {
      // Request appropriate storage permissions based on Android version
      // For Android 13+ (API 33+), we need to request specific media permissions
      if (await Permission.photos.isPermanentlyDenied ||
          await Permission.videos.isPermanentlyDenied ||
          await Permission.audio.isPermanentlyDenied ||
          await Permission.manageExternalStorage.isPermanentlyDenied) {
        // Show dialog to open settings
        setState(() {
          _errorMessage =
              'Please grant storage permissions in app settings to save received files';
        });
        await openAppSettings();
        return;
      }

      // Try to request permissions
      // On Android 13+, request specific media permissions
      final statuses = await [
        Permission.photos,
        Permission.videos,
        Permission.audio,
        Permission.manageExternalStorage,
      ].request();

      // Check if we have at least some permission
      // On Android 13+, we might not get all permissions but can still save to app directory
      statuses.values.any((status) => status.isGranted) ||
          statuses.values.any((status) => status.isLimited);

      // Request notification permission for Android 13+
      if (await Permission.notification.isDenied) {
        await Permission.notification.request();
      }

      setState(() {
        _errorMessage = null;
      });

      final ipAddress = await _service.startServer(
        onProgress: (progress) {
          setState(() {
            _isReceiving = true;
            _progress = progress;
          });
        },
        onComplete: (filePath) {
          setState(() {
            _isReceiving = false;
            _receivedFilePath = filePath;
          });
        },
        onError: (error) {
          setState(() {
            _isReceiving = false;
            _errorMessage = error;
          });
        },
      );

      setState(() {
        _ipAddress = ipAddress;
        _isServerRunning = true;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to start server: $e';
      });
    }
  }

  void _copyIpAddress() {
    if (_ipAddress != null) {
      Clipboard.setData(ClipboardData(text: _ipAddress!));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('IP address copied to clipboard'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Receive File'), centerTitle: true),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Instructions
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'How to receive',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        '1. Make sure both devices are on the same Wi-Fi network',
                      ),
                      const SizedBox(height: 4),
                      const Text('2. Share your IP address with the sender'),
                      const SizedBox(height: 4),
                      const Text(
                        '3. Wait for the sender to initiate the transfer',
                      ),
                      const SizedBox(height: 4),
                      const Text('4. Files will be saved to Downloads/GSender'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Server Status
              if (_isServerRunning && _ipAddress != null)
                Card(
                  color: Colors.green[50],
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: Colors.green,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Ready to receive',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green[800],
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.green[200]!,
                              width: 2,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'Your IP Address',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: Colors.grey[600]),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    _ipAddress!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          fontFamily: 'monospace',
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.primary,
                                        ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    onPressed: _copyIpAddress,
                                    icon: const Icon(Icons.copy),
                                    tooltip: 'Copy IP address',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (_errorMessage != null)
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              const SizedBox(height: 24),

              // Receiving Progress
              if (_isReceiving) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Receiving file...',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${_progress.toStringAsFixed(1)}%',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyLarge,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        LinearProgressIndicator(
                          value: _progress / 100,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              // Success Message
              if (_receivedFilePath != null)
                Card(
                  color: Colors.green[100],
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.check_circle_outline,
                              color: Colors.green[800],
                              size: 32,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'File received successfully!',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      color: Colors.green[800],
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.folder, color: Colors.green[700]),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _receivedFilePath!,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(fontFamily: 'monospace'),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              const SizedBox(height: 24),

              // Waiting Animation
              if (_isServerRunning &&
                  !_isReceiving &&
                  _receivedFilePath == null)
                Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.wifi_tethering,
                        size: 80,
                        color: Theme.of(
                          context,
                        ).colorScheme.primary.withOpacity(0.5),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Waiting for sender...',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
