import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/file_transfer_service.dart';

/// Screen for sending files to another device
class SenderScreen extends StatefulWidget {
  const SenderScreen({super.key});

  @override
  State<SenderScreen> createState() => _SenderScreenState();
}

class _SenderScreenState extends State<SenderScreen> {
  final _service = FileTransferService();
  final _ipController = TextEditingController();

  String? _selectedFilePath;
  String? _selectedFileName;
  int? _selectedFileSize;

  bool _isTransferring = false;
  double _progress = 0.0;
  String? _errorMessage;
  bool _transferComplete = false;

  @override
  void dispose() {
    _ipController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      // Request appropriate storage permissions based on Android version

      // For Android 13+ (API 33+), we don't need storage permission for file picker
      // The file_picker plugin handles scoped storage automatically
      // But we still request it for compatibility
      if (await Permission.photos.isPermanentlyDenied ||
          await Permission.videos.isPermanentlyDenied ||
          await Permission.audio.isPermanentlyDenied) {
        // Show dialog to open settings
        setState(() {
          _errorMessage = 'Please grant storage permissions in app settings';
        });
        await openAppSettings();
        return;
      }

      // Try to request permissions
      // On Android 13+, these will automatically be granted or not needed
      final statuses = await [
        Permission.photos,
        Permission.videos,
        Permission.audio,
      ].request();

      // Check if any permission is granted or if we're on Android 13+ where it's not needed
      statuses.values.any((status) => status.isGranted) ||
          statuses.values.any((status) => status.isLimited);

      // On Android 13+, even if permissions show as denied, file_picker will work
      // So we proceed anyway

      // Pick file
      final result = await FilePicker.platform.pickFiles();

      if (result != null && result.files.single.path != null) {
        setState(() {
          _selectedFilePath = result.files.single.path;
          _selectedFileName = result.files.single.name;
          _selectedFileSize = result.files.single.size;
          _errorMessage = null;
          _transferComplete = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to pick file: $e';
      });
    }
  }

  Future<void> _sendFile() async {
    if (_selectedFilePath == null) {
      setState(() {
        _errorMessage = 'Please select a file first';
      });
      return;
    }

    final ipAddress = _ipController.text.trim();
    if (ipAddress.isEmpty) {
      setState(() {
        _errorMessage = 'Please enter receiver IP address';
      });
      return;
    }

    // Validate IP address format
    final ipRegex = RegExp(r'^(\d{1,3}\.){3}\d{1,3}$');
    if (!ipRegex.hasMatch(ipAddress)) {
      setState(() {
        _errorMessage = 'Invalid IP address format';
      });
      return;
    }

    setState(() {
      _isTransferring = true;
      _progress = 0.0;
      _errorMessage = null;
      _transferComplete = false;
    });

    await _service.sendFile(
      ipAddress: ipAddress,
      filePath: _selectedFilePath!,
      onProgress: (progress) {
        setState(() {
          _progress = progress;
        });
      },
      onComplete: () {
        setState(() {
          _isTransferring = false;
          _transferComplete = true;
        });
      },
      onError: (error) {
        setState(() {
          _isTransferring = false;
          _errorMessage = error;
        });
      },
    );
  }

  void _cancelTransfer() {
    _service.cancelTransfer();
    setState(() {
      _isTransferring = false;
      _errorMessage = 'Transfer cancelled';
    });
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(2)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Send File'), centerTitle: true),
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
                            'How to send',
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
                      const Text(
                        '2. Get the IP address from the receiver device',
                      ),
                      const SizedBox(height: 4),
                      const Text('3. Select a file and enter the receiver IP'),
                      const SizedBox(height: 4),
                      const Text('4. Tap Send to start the transfer'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // File Selection
              if (_selectedFilePath == null)
                ElevatedButton.icon(
                  onPressed: _isTransferring ? null : _pickFile,
                  icon: const Icon(Icons.attach_file),
                  label: const Text('Select File'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                  ),
                )
              else
                Card(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.insert_drive_file,
                              color: Theme.of(
                                context,
                              ).colorScheme.onPrimaryContainer,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _selectedFileName ?? 'Unknown',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onPrimaryContainer,
                                        ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _formatFileSize(_selectedFileSize ?? 0),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onPrimaryContainer
                                              .withOpacity(0.7),
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            if (!_isTransferring)
                              IconButton(
                                onPressed: () {
                                  setState(() {
                                    _selectedFilePath = null;
                                    _selectedFileName = null;
                                    _selectedFileSize = null;
                                  });
                                },
                                icon: const Icon(Icons.close),
                                color: Theme.of(
                                  context,
                                ).colorScheme.onPrimaryContainer,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 24),

              // IP Address Input
              TextField(
                controller: _ipController,
                enabled: !_isTransferring,
                decoration: InputDecoration(
                  labelText: 'Receiver IP Address',
                  hintText: '192.168.1.100',
                  prefixIcon: const Icon(Icons.wifi),
                  border: const OutlineInputBorder(),
                  helperText: 'Enter the IP address shown on receiver device',
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 24),

              // Progress
              if (_isTransferring) ...[
                LinearProgressIndicator(
                  value: _progress / 100,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 8),
                Text(
                  '${_progress.toStringAsFixed(1)}%',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // Error Message
              if (_errorMessage != null)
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

              // Success Message
              if (_transferComplete)
                Card(
                  color: Colors.green[100],
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_outline,
                          color: Colors.green[800],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'File sent successfully!',
                            style: TextStyle(
                              color: Colors.green[800],
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              const SizedBox(height: 24),

              // Send/Cancel Button
              if (_isTransferring)
                FilledButton.tonalIcon(
                  onPressed: _cancelTransfer,
                  icon: const Icon(Icons.close),
                  label: const Text('Cancel Transfer'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                  ),
                )
              else
                FilledButton.icon(
                  onPressed: _selectedFilePath != null ? _sendFile : null,
                  icon: const Icon(Icons.send),
                  label: const Text('Send File'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
