import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'screens/main_shell.dart';
import 'state/finance_provider.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es_MX', null);
  runApp(const FinancifyApp());
}

class FinancifyApp extends StatelessWidget {
  final FinanceProvider? provider;

  const FinancifyApp({super.key, this.provider});

  @override
  Widget build(BuildContext context) {
    final app = Builder(
      builder: (ctx) {
        final mode = ctx.select<FinanceProvider, ThemeMode>((p) => p.themeMode);
        return MaterialApp(
          title: 'Financify',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: mode,
          navigatorObservers: [_UnfocusOnNavigateObserver()],
          builder: (context, child) {
            final dark = Theme.of(context).brightness == Brightness.dark;
            AppColors.isDark = dark;
            return KeyedSubtree(
              key: ValueKey('theme_${dark ? 'dark' : 'light'}'),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: const _RootGate(),
        );
      },
    );

    if (provider != null) {
      return ChangeNotifierProvider<FinanceProvider>.value(
        value: provider!,
        child: app,
      );
    }

    return ChangeNotifierProvider<FinanceProvider>(
      create: (_) => FinanceProvider()..initialize(),
      child: app,
    );
  }
}

class _UnfocusOnNavigateObserver extends NavigatorObserver {
  void _unfocus() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _unfocus();
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unfocus());
    super.didPop(route, previousRoute);
  }
}

class _RootGate extends StatefulWidget {
  const _RootGate();

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<FinanceProvider>().onAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.select<FinanceProvider, bool>((p) => p.isLoading);
    if (isLoading) {
      return Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }
    return const MainShell();
  }
}
