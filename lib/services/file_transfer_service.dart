import 'dart:io';
import 'dart:async';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

/// Service responsible for handling file transfers over TCP sockets
/// Supports both server (receiver) and client (sender) modes
class FileTransferService {
  static const int defaultPort = 8888;
  static const int bufferSize =
      64 * 1024; // 64KB chunks for optimal performance

  ServerSocket? _serverSocket;
  Socket? _clientSocket;
  bool _isCancelled = false;

  /// Start server to receive files
  /// Returns the server's IP address
  Future<String> startServer({
    required Function(double progress) onProgress,
    required Function(String filePath) onComplete,
    required Function(String error) onError,
  }) async {
    try {
      _isCancelled = false;

      // Get the device's local IP address
      final String ipAddress = await _getLocalIpAddress();

      // Start server socket
      _serverSocket = await ServerSocket.bind(
        InternetAddress.anyIPv4,
        defaultPort,
      );

      print('Server started on $ipAddress:$defaultPort');

      // Listen for incoming connections
      _serverSocket!.listen((Socket client) async {
        try {
          await _receiveFile(
            client: client,
            onProgress: onProgress,
            onComplete: onComplete,
            onError: onError,
          );
        } catch (e) {
          onError('Error receiving file: $e');
        }
      });

      return ipAddress;
    } catch (e) {
      onError('Failed to start server: $e');
      rethrow;
    }
  }

  /// Send file to receiver
  Future<void> sendFile({
    required String ipAddress,
    required String filePath,
    required Function(double progress) onProgress,
    required Function() onComplete,
    required Function(String error) onError,
  }) async {
    try {
      _isCancelled = false;

      final file = File(filePath);
      if (!await file.exists()) {
        onError('File does not exist');
        return;
      }

      final fileSize = await file.length();
      final fileName = file.path.split(Platform.pathSeparator).last;

      // Connect to server
      _clientSocket = await Socket.connect(
        ipAddress,
        defaultPort,
        timeout: const Duration(seconds: 10),
      );

      print('Connected to server at $ipAddress:$defaultPort');

      // Send metadata (filename length, filename, file size)
      final fileNameBytes = fileName.codeUnits;
      final fileNameLength = fileNameBytes.length;

      // Protocol: [4 bytes: filename length][filename bytes][8 bytes: file size][file data]
      final metadataBuffer = BytesBuilder();
      metadataBuffer.add(_intToBytes(fileNameLength, 4));
      metadataBuffer.add(fileNameBytes);
      metadataBuffer.add(_intToBytes(fileSize, 8));

      _clientSocket!.add(metadataBuffer.toBytes());
      await _clientSocket!.flush();

      // Send file data in chunks
      int bytesSent = 0;
      final fileStream = file.openRead();

      await for (var chunk in fileStream) {
        if (_isCancelled) {
          throw Exception('Transfer cancelled');
        }

        _clientSocket!.add(chunk);
        bytesSent += chunk.length;

        // Update progress
        final progress = (bytesSent / fileSize) * 100;
        onProgress(progress);
      }

      await _clientSocket!.flush();
      await _clientSocket!.close();

      print('File sent successfully: $fileName ($fileSize bytes)');
      onComplete();
    } on SocketException catch (e) {
      onError('Connection failed: ${e.message}');
    } on TimeoutException catch (_) {
      onError('Connection timeout');
    } catch (e) {
      onError('Failed to send file: $e');
    }
  }

  /// Receive file from sender
  Future<void> _receiveFile({
    required Socket client,
    required Function(double progress) onProgress,
    required Function(String filePath) onComplete,
    required Function(String error) onError,
  }) async {
    try {
      _clientSocket = client;
      final receivedData = <int>[];

      // State machine for parsing protocol
      int? fileNameLength;
      String? fileName;
      int? fileSize;
      File? outputFile;
      IOSink? fileSink;
      int fileDataReceived = 0;

      await for (var data in client) {
        if (_isCancelled) {
          throw Exception('Transfer cancelled');
        }

        receivedData.addAll(data);

        // Parse metadata
        if (fileNameLength == null && receivedData.length >= 4) {
          fileNameLength = _bytesToInt(receivedData.sublist(0, 4));
          print('Filename length: $fileNameLength');
        }

        if (fileNameLength != null &&
            fileName == null &&
            receivedData.length >= 4 + fileNameLength) {
          final fileNameBytes = receivedData.sublist(4, 4 + fileNameLength);
          fileName = String.fromCharCodes(fileNameBytes);
          print('Filename: $fileName');
        }

        if (fileName != null &&
            fileSize == null &&
            receivedData.length >= 4 + fileNameLength! + 8) {
          final fileSizeBytes = receivedData.sublist(
            4 + fileNameLength,
            4 + fileNameLength + 8,
          );
          fileSize = _bytesToInt(fileSizeBytes);
          print('File size: $fileSize bytes');

          // Prepare output file
          final directory = await _getDownloadDirectory();
          outputFile = File('${directory.path}/$fileName');
          fileSink = outputFile.openWrite();

          // Write any remaining data that's part of the file
          final headerSize = 4 + fileNameLength + 8;
          if (receivedData.length > headerSize) {
            final fileData = receivedData.sublist(headerSize);
            fileSink.add(fileData);
            fileDataReceived += fileData.length;

            final progress = (fileDataReceived / fileSize) * 100;
            onProgress(progress);
          }

          receivedData.clear();
        } else if (fileSink != null && fileSize != null) {
          // Write file data
          fileSink.add(data);
          fileDataReceived += data.length;

          final progress = (fileDataReceived / fileSize) * 100;
          onProgress(progress);

          // Check if transfer is complete
          if (fileDataReceived >= fileSize) {
            await fileSink.flush();
            await fileSink.close();
            await client.close();

            print('File received successfully: ${outputFile!.path}');
            onComplete(outputFile.path);
            return;
          }
        }
      }

      // If we exit the loop without completing, there was an error
      if (fileSink != null) {
        await fileSink.close();
      }
      onError('Connection closed unexpectedly');
    } catch (e) {
      onError('Failed to receive file: $e');
    }
  }

  /// Cancel ongoing transfer
  void cancelTransfer() {
    _isCancelled = true;
    _clientSocket?.close();
  }

  /// Stop server
  Future<void> stopServer() async {
    await _serverSocket?.close();
    _serverSocket = null;
  }

  /// Get local IP address of the device
  Future<String> _getLocalIpAddress() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );

      for (var interface in interfaces) {
        for (var addr in interface.addresses) {
          // Return the first non-loopback IPv4 address
          if (!addr.isLoopback && addr.type == InternetAddressType.IPv4) {
            return addr.address;
          }
        }
      }

      return '0.0.0.0';
    } catch (e) {
      throw Exception('Failed to get IP address: $e');
    }
  }

  /// Get download directory
  Future<Directory> _getDownloadDirectory() async {
    if (Platform.isAndroid) {
      // For Android, use public Downloads folder
      // Different approaches for different Android versions

      try {
        // Try to use the public Downloads directory
        // Path: /storage/emulated/0/Download/GSender
        final downloadsPath = '/storage/emulated/0/Download';
        final gSenderDir = Directory('$downloadsPath/GSender');

        // Create directory if it doesn't exist
        if (!await gSenderDir.exists()) {
          try {
            await gSenderDir.create(recursive: true);
            print('Created Downloads/GSender directory: ${gSenderDir.path}');
          } catch (e) {
            print('Failed to create Downloads/GSender directory: $e');
            // If we can't create in Downloads, try alternative path
            throw e;
          }
        }

        return gSenderDir;
      } catch (e) {
        print('Failed to access Downloads folder: $e');

        // Fallback 1: Try /storage/emulated/0/Downloads (with 's')
        try {
          final downloadsPath = '/storage/emulated/0/Downloads';
          final gSenderDir = Directory('$downloadsPath/GSender');

          if (!await gSenderDir.exists()) {
            await gSenderDir.create(recursive: true);
          }

          print('Using Downloads (with s) folder: ${gSenderDir.path}');
          return gSenderDir;
        } catch (e2) {
          print('Failed to use Downloads (with s) folder: $e2');
        }

        // Fallback 2: Use external storage directory
        try {
          final directory = await getExternalStorageDirectory();
          if (directory != null) {
            // Navigate up to get to storage root, then to Downloads
            final pathParts = directory.path.split('/');
            final storageIndex = pathParts.indexOf('Android');
            if (storageIndex > 0) {
              final storagePath = pathParts.sublist(0, storageIndex).join('/');
              final downloadsDir = Directory('$storagePath/Download/GSender');

              if (!await downloadsDir.exists()) {
                await downloadsDir.create(recursive: true);
              }

              print('Using computed Downloads path: ${downloadsDir.path}');
              return downloadsDir;
            }
          }
        } catch (e3) {
          print('Failed to compute Downloads path: $e3');
        }

        // Fallback 3: Use app-specific external storage (last resort)
        final directory = await getExternalStorageDirectory();
        if (directory != null) {
          final gSenderDir = Directory('${directory.path}/GSender');
          if (!await gSenderDir.exists()) {
            await gSenderDir.create(recursive: true);
          }
          print('Using app-specific storage (fallback): ${gSenderDir.path}');
          return gSenderDir;
        }

        // Fallback 4: Use app documents directory (absolute last resort)
        final appDocsDir = await getApplicationDocumentsDirectory();
        final gSenderDir = Directory('${appDocsDir.path}/GSender');
        if (!await gSenderDir.exists()) {
          await gSenderDir.create(recursive: true);
        }
        print(
          'Using app documents directory (last resort): ${gSenderDir.path}',
        );
        return gSenderDir;
      }
    } else if (Platform.isIOS) {
      // For iOS, use app's documents directory
      // iOS doesn't have a public Downloads folder accessible to apps
      final directory = await getApplicationDocumentsDirectory();
      final gSenderDir = Directory('${directory.path}/GSender');
      if (!await gSenderDir.exists()) {
        await gSenderDir.create(recursive: true);
      }
      print('Using iOS documents directory: ${gSenderDir.path}');
      return gSenderDir;
    } else {
      throw UnsupportedError('Platform not supported');
    }
  }

  /// Convert integer to bytes (big-endian)
  List<int> _intToBytes(int value, int length) {
    final bytes = <int>[];
    for (int i = length - 1; i >= 0; i--) {
      bytes.add((value >> (i * 8)) & 0xFF);
    }
    return bytes;
  }

  /// Convert bytes to integer (big-endian)
  int _bytesToInt(List<int> bytes) {
    int value = 0;
    for (int i = 0; i < bytes.length; i++) {
      value = (value << 8) | bytes[i];
    }
    return value;
  }
}
