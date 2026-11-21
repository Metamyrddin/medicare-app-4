import 'package:permission_handler/permission_handler.dart';

class ReleasePermissions {
  static Future<bool> microphone() async {
    try {
      final status = await Permission.microphone.request();
      return status.isGranted || status.isLimited;
    } catch (_) {
      // Desktop builds have no Android permission sheet. Let speech try.
      return true;
    }
  }
}

/// Desktop registrant. Android uses the native plugin only for the manifest merge.
class ReleasePermissionsStub {
  static void registerWith() {}
}
