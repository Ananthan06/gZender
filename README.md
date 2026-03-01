# GSender - Wi-Fi File Transfer App

A Flutter application for transferring files between mobile devices over Wi-Fi using TCP sockets.

## Features

✅ Cross-platform (Android & iOS)  
✅ File transfer over local Wi-Fi network  
✅ Real-time progress tracking  
✅ Support for large files (100MB+)  
✅ Material 3 UI design  
✅ Comprehensive error handling  

## Quick Start

### Prerequisites
- Flutter SDK (3.9.2 or higher)
- Two mobile devices on the same Wi-Fi network

### Installation

1. Clone and navigate to the project:
```bash
cd D:\GSender
```

2. Install dependencies:
```bash
flutter pub get
```

3. Run on device:
```bash
flutter run
```

## How to Use

### Receiving Files
1. Open the app and tap **"Receive File"**
2. Note the IP address displayed (e.g., 192.168.1.100)
3. Share this IP with the sender
4. Wait for the file transfer to begin

### Sending Files
1. Open the app and tap **"Send File"**
2. Tap **"Select File"** and choose a file
3. Enter the receiver's IP address
4. Tap **"Send File"** to start the transfer

## Architecture

```
lib/
├── main.dart                          # App entry point
├── services/
│   └── file_transfer_service.dart    # TCP socket implementation
└── screens/
    ├── home_screen.dart              # Landing page
    ├── sender_screen.dart            # File sending UI
    └── receiver_screen.dart          # File receiving UI
```

## Technical Details

- **Protocol**: Custom TCP socket protocol on port 8888
- **Buffer Size**: 64KB chunks for optimal performance
- **File Storage**: 
  - Android: `/storage/emulated/0/Download/GSender`
  - iOS: `Documents/GSender`

## Dependencies

- `file_picker` - File selection
- `permission_handler` - Runtime permissions
- `network_info_plus` - Network information
- `path_provider` - File system paths

## Permissions

### Android
- Internet access
- Network state access
- Storage read/write
- Media access (Android 13+)

### iOS
- Photo library access
- Local network access

## Documentation

For detailed implementation guide, see the walkthrough documentation in the artifacts folder.

## License

This project is created for educational purposes.
