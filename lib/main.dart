import 'package:flutter/material.dart';

import 'services/embedded_mock_api.dart';
import 'services/http_housekeeping_api.dart';
import 'services/local_store.dart';
import 'state/app_controller.dart';
import 'ui/screens/login_screen.dart';
import 'ui/screens/rooms_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await LocalStore.create();
  final api = store.useLiveApi
      ? HttpHousekeepingApi(baseUrl: store.apiBaseUrl)
      : EmbeddedMockApi();
  final controller = AppController(store: store, api: api);
  await controller.initialize();
  runApp(HousekeepingApp(controller: controller));
}

class HousekeepingApp extends StatelessWidget {
  final AppController controller;
  const HousekeepingApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Housekeeping Companion',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          home: controller.isAuthenticated
              ? RoomsScreen(controller: controller)
              : LoginScreen(controller: controller),
        );
      },
    );
  }
}
