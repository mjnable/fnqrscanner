// Applies this app's settings to the android/ and ios/ folders that
// `flutter create` generates. Safe to run more than once.
//
//   dart run tool/configure_platforms.dart
//
// Android: INTERNET permission in the main manifest (the generated one only
//          has it in debug/profile, so release builds could not reach the
//          API), CAMERA permission, and the app label.
// iOS:     NSCameraUsageDescription (required, or the app is killed when it
//          opens the camera) and the display name.
import 'dart:io';

const appName = 'FN Invoice Verifier';
const cameraUsage =
    'The camera is used only to read the QR code of the invoice to verify.';

void main() {
  var ok = true;
  ok &= _android(File('android/app/src/main/AndroidManifest.xml'));
  ok &= _ios(File('ios/Runner/Info.plist'));
  if (!ok) {
    stderr.writeln('\nRun `flutter create .` first (see README).');
    exitCode = 1;
  }
}

bool _android(File manifest) {
  if (!manifest.existsSync()) {
    stderr.writeln('Missing ${manifest.path}');
    return false;
  }
  var xml = manifest.readAsStringSync();
  for (final permission in ['INTERNET', 'CAMERA']) {
    final line =
        '<uses-permission android:name="android.permission.$permission"/>';
    if (!xml.contains('android.permission.$permission"')) {
      xml = xml.replaceFirst('<application', '$line\n    <application');
    }
  }
  xml = xml.replaceFirst(
    RegExp(r'android:label="[^"]*"'),
    'android:label="$appName"',
  );
  manifest.writeAsStringSync(xml);
  stdout.writeln('Updated ${manifest.path}');
  return true;
}

bool _ios(File plist) {
  if (!plist.existsSync()) {
    stderr.writeln('Missing ${plist.path}');
    return false;
  }
  var xml = plist.readAsStringSync();
  if (!xml.contains('NSCameraUsageDescription')) {
    xml = xml.replaceFirst(
      '<dict>',
      '<dict>\n\t<key>NSCameraUsageDescription</key>\n'
          '\t<string>$cameraUsage</string>',
    );
  }
  xml = xml.replaceFirstMapped(
    RegExp(r'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)'),
    (m) => '${m[1]}$appName${m[2]}',
  );
  plist.writeAsStringSync(xml);
  stdout.writeln('Updated ${plist.path}');
  return true;
}
