import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app/app.dart';
import 'core/data/firebase_emulators.dart';
import 'core/data/firestore_provider.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'DM Sans',
    ], await rootBundle.loadString('assets/fonts/DMSans-OFL.txt'));
    yield LicenseEntryWithLineBreaks(const [
      'Space Grotesk',
    ], await rootBundle.loadString('assets/fonts/SpaceGrotesk-OFL.txt'));
  });
  // Clean web URLs (/projects instead of /#/projects).
  usePathUrlStrategy();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  keepDataOnDevice();
  if (useFirebaseEmulators) await connectToFirebaseEmulators();
  // Wait for any saved session to be restored, so the first route is resolved
  // with the correct signed-in state instead of flashing the login page.
  await FirebaseAuth.instance.authStateChanges().first;

  runApp(const ProviderScope(child: TasklyApp()));
}
