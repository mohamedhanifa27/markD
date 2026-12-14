import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/attendance_provider.dart';
import 'core/services/notification_service.dart';
import 'core/services/widget_sync_service.dart';
import 'core/theme/app_theme.dart';
import 'ui/screens/home_shell.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/widgets/markd_brand.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.scaffoldBg,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // Render the first frame immediately; initialize native widget & timezone DB
  // right after the UI paints so cold-start stays instant.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(WidgetSyncService.instance.initialize());
    unawaited(NotificationService.instance.initialize());
  });

  runApp(const ProviderScope(child: MarkdApp()));
}

class MarkdApp extends StatefulWidget {
  const MarkdApp({
    super.key,
    this.showIntro = true,
    this.playIntroAudio = true,
  });

  final bool showIntro;
  final bool playIntroAudio;

  @override
  State<MarkdApp> createState() => _MarkdAppState();
}

class _MarkdAppState extends State<MarkdApp> {
  late bool _showIntro = widget.showIntro;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'markD',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      builder: (context, child) {
        return Stack(
          fit: StackFit.expand,
          children: [
            child ?? const SizedBox.shrink(),
            if (_showIntro)
              Positioned.fill(
                child: MarkDIntroOverlay(
                  playAudio: widget.playIntroAudio,
                  onCompleted: () {
                    if (mounted) {
                      setState(() => _showIntro = false);
                    }
                  },
                ),
              ),
          ],
        );
      },
      routes: {
        '/': (_) => const _AppGate(),
        '/calendar': (_) => const _AppGate(targetTabIndex: 1),
        '/analytics': (_) => const _AppGate(targetTabIndex: 2),
        '/settings': (_) => const _AppGate(targetTabIndex: 3),
      },
    );
  }
}

class _AppGate extends ConsumerWidget {
  const _AppGate({this.targetTabIndex = 0});

  final int targetTabIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncState = ref.watch(appStateProvider);
    return asyncState.when(
      loading: () => const _MinimalBootLoader(),
      error: (err, _) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Boot error: $err',
              style: AppTheme.pixel(color: AppTheme.dangerRed),
            ),
          ),
        ),
      ),
      data: (dash) => dash.isOnboarded
          ? HomeShell(initialIndex: targetTabIndex)
          : const OnboardingScreen(),
    );
  }
}

class _MinimalBootLoader extends StatelessWidget {
  const _MinimalBootLoader();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppTheme.scaffoldBg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MarkDWordmark(fontSize: 24),
            SizedBox(height: 16),
            MarkDLoadingIndicator(
              width: 196,
              label: 'INITIALIZING ENGINE...',
            ),
          ],
        ),
      ),
    );
  }
}
