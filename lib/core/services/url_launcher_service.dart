import 'package:flutter/foundation.dart';

import 'url_launcher_stub.dart' if (dart.library.html) 'url_launcher_web.dart';

class UrlLauncherService {
  UrlLauncherService._();

  @visibleForTesting
  static VoidCallback? debugOnLaunchWhatsAppContacts;

  static void launchTel(String phoneNumber) {
    launchTelUrl(phoneNumber);
  }

  static void launchWhatsApp(String phoneNumber, [String? message]) {
    launchWhatsAppUrl(phoneNumber, message);
  }

  /// Opens the WhatsApp application directly to the contacts / chats view
  /// so the user can choose who to call and place a voice or video call.
  static void launchWhatsAppContacts() {
    debugOnLaunchWhatsAppContacts?.call();
    launchWhatsAppContactsUrl();
  }
}
