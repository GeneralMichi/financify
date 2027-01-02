import 'package:financify/data/database_helper.dart';
import 'package:financify/models/account.dart';
import 'package:financify/models/recurring_item.dart';
import 'package:financify/models/transaction.dart';
import 'package:financify/screens/accounts_screen.dart';
import 'package:financify/screens/bank_ecosystem_detail_screen.dart';
import 'package:financify/screens/home_screen.dart';
import 'package:financify/screens/loan_detail_screen.dart';
import 'package:financify/screens/subscriptions_credits_screen.dart';
import 'package:financify/state/finance_provider.dart';
import 'package:financify/theme/app_theme.dart';
import 'package:financify/widgets/bank_ecosystem_card_widget.dart';
import 'package:financify/widgets/bank_group_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_MX', null);
    sqfliteFfiInit();
  });

  Future<({Database db, FinanceProvider provider})> seedProvider(
    WidgetTester tester,
  ) async {
    final res = await tester.runAsync(() async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 7,
          onConfigure: (d) async {
            await d.execute('PRAGMA foreign_keys = ON');
          },
          onCreate: DatabaseHelper.onCreateDb,
        ),
      );
      DatabaseHelper.instance.setTestDatabase(db);

      final provider = FinanceProvider(db: DatabaseHelper.instance);

      final revBase = Account(
        id: 'rev_base',
        name: 'Revolut MXN',
        institution: 'Revolut',
        type: AccountType.debit,
        balance: 150.0,
        lastFourDigits: '4321',
        colorHex: 0xFF0F766E,
        createdAt: DateTime(2026, 12, 1),
      );
      final revSavings = Account(
        id: 'rev_sav',
        name: 'Revolut Rendimientos Diarios',
        institution: 'Revolut',
        type: AccountType.revolutSavings,
        balance: 3444.64,
        annualInterestRate: 15.0,
        parentAccountId: 'rev_base',
        colorHex: 0xFF0F766E,
        createdAt: DateTime(2026, 12, 2),
      );
      final didiCard = Account(
        id: 'didi_card',
        name: 'DiDiCard',
        institution: 'DiDi',
        type: AccountType.creditCard,
        balance: 4147.16,
        lastFourDigits: '1234',
        creditLimit: 10800.0,
        noInterestPayment: 4147.16,
        minimumPayment: 198.34,
        annualInterestRate: 60.0,
        paymentDueDay: 18,
        statementCutDay: 3,
        colorHex: 0xFFEA580C,
        createdAt: DateTime(2026, 12, 3),
      );
      final didiLoan = Account(
        id: 'didi_loan',
        name: 'Préstamo Personal',
        institution: 'DiDi',
        type: AccountType.loan,
        balance: 3973.26,
        creditLimit: 8000.0,
        minimumPayment: 993.32,
        annualInterestRate: 470.97,
        paymentFrequency: LoanPaymentFrequency.biweekly,
        paymentDueDay: 15,
        secondPaymentDueDay: 30,
        colorHex: 0xFFEA580C,
        createdAt: DateTime(2026, 12, 4),
      );
      final rappiCard = Account(
        id: 'rappi_card',
        name: 'RappiCard',
        institution: 'RappiCard',
        type: AccountType.creditCard,
        balance: 18019.91,
        lastFourDigits: '5678',
        creditLimit: 30000.0,
        noInterestPayment: 18019.91,
        minimumPayment: 1801.99,
        annualInterestRate: 65.0,
        paymentDueDay: 15,
        colorHex: 0xFF1F2937,
        createdAt: DateTime(2026, 12, 5),
      );

      await provider.saveAccount(revBase);
      await provider.saveAccount(revSavings);
      await provider.saveAccount(didiCard);
      await provider.saveAccount(didiLoan);
      await provider.saveAccount(rappiCard);

      await provider.addTransaction(
        FinanceTransaction(
          id: 'tx_1',
          accountId: 'didi_card',
          title: 'Supermercado Ejemplo',
          amount: 350.0,
          type: TransactionType.expense,
          category: 'Supermercados',
          date: DateTime(2027, 1, 1),
        ),
      );

      await provider.saveRecurringItem(
        RecurringItem(
          id: 'rec_loan',
          name: 'Préstamo Personal (quincenal)',
          kind: RecurringKind.activeCredit,
          monthlyAmount: 993.32,
          frequency: PaymentFrequency.biweekly,
          billingDay: 15,
          secondBillingDay: 30,
          accountId: 'didi_loan',
          totalInstallments: 12,
          paidInstallments: 8,
          totalOriginalAmount: 8000.0,
          remainingBalance: 3973.26,
          interestRate: 470.97,
          createdAt: DateTime(2026, 12, 4),
        ),
      );

      return (db: db, provider: provider);
    });
    return res!;
  }

  Future<void> disposeEnv(WidgetTester tester, Database db) async {
    await tester.runAsync(() async {
      DatabaseHelper.instance.resetTestDatabase();
      await db.close();
    });
  }

  Widget wrapScreen({
    required FinanceProvider provider,
    required Widget child,
    Brightness brightness = Brightness.dark,
    double textScale = 1.0,
  }) {
    AppColors.isDark = brightness == Brightness.dark;
    return ChangeNotifierProvider<FinanceProvider>.value(
      value: provider,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light,
        builder: (context, widget) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: widget!,
        ),
        home: child,
      ),
    );
  }

  group('UI Widget Tests (Narrow 360dp + Privacy + Ecosystem)', () {
    testWidgets(
      'HomeScreen groups DiDi into a single clean card without ChoiceChips and opens BankEcosystemDetailScreen',
      (tester) async {
        final env = await seedProvider(tester);
        addTearDown(() => disposeEnv(tester, env.db));

        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrapScreen(
            provider: env.provider,
            child: const HomeScreen(),
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(PageView),
            matching: find.byType(ChoiceChip),
          ),
          findsNothing,
        );
        expect(find.text('Financify'), findsOneWidget);

        // Swipe PageView to the DiDi ecosystem card
        await tester.drag(find.byType(PageView), const Offset(-320, 0));
        await tester.pumpAndSettle();

        expect(find.byType(BankEcosystemCardWidget), findsOneWidget);
        expect(find.text('DiDi'), findsOneWidget);

        // Tapping the unified DiDi card opens BankEcosystemDetailScreen
        await tester.tap(find.byType(BankEcosystemCardWidget));
        await tester.pumpAndSettle();

        expect(find.byType(BankEcosystemDetailScreen), findsOneWidget);
        expect(find.text('Productos de DiDi (2)'), findsOneWidget);
        expect(find.text('DiDiCard'), findsOneWidget);
        expect(find.text('Préstamo Personal'), findsOneWidget);
      },
    );

    testWidgets(
      'AccountsScreen renders collapsible BankGroupCard with short DiDi title and expands inline without overflow',
      (tester) async {
        final env = await seedProvider(tester);
        addTearDown(() => disposeEnv(tester, env.db));

        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrapScreen(
            provider: env.provider,
            child: const AccountsScreen(),
            brightness: Brightness.dark,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Mis Cuentas'), findsOneWidget);
        expect(find.byType(BankGroupCard), findsNWidgets(2));
        expect(find.text('DiDi'), findsOneWidget);
        expect(find.text('DiDi (Card / Cuenta / Préstamos)'), findsNothing);

        // Scroll to DiDi card and tap chevron to expand inline
        await tester.scrollUntilVisible(
          find.text('DiDi'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        final didiCard = find.ancestor(
          of: find.text('DiDi'),
          matching: find.byType(BankGroupCard),
        );
        final expandBtn = find.descendant(
          of: didiCard,
          matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
        );
        await tester.tap(expandBtn);
        await tester.pumpAndSettle();

        expect(find.text('DiDiCard'), findsOneWidget);
        expect(find.text('Préstamo Personal'), findsOneWidget);
      },
    );

    testWidgets(
      'LoanDetailScreen renders biweekly schedule, interest estimate, and respects light theme + 1.3x scale',
      (tester) async {
        final env = await seedProvider(tester);
        addTearDown(() => disposeEnv(tester, env.db));

        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrapScreen(
            provider: env.provider,
            child: const LoanDetailScreen(accountId: 'didi_loan'),
            brightness: Brightness.light,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Detalle de Préstamo'), findsOneWidget);
        expect(find.text('Quincenal'), findsOneWidget);
        expect(find.text('Interés estimado por periodo'), findsOneWidget);
      },
    );

    testWidgets(
      'SubscriptionsCreditsScreen renders cleanly across tabs at 360dp + 1.3x scale',
      (tester) async {
        final env = await seedProvider(tester);
        addTearDown(() => disposeEnv(tester, env.db));

        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrapScreen(
            provider: env.provider,
            child: const SubscriptionsCreditsScreen(),
            brightness: Brightness.dark,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pagos e Ingresos Fijos'), findsOneWidget);
        await tester.tap(find.textContaining('MSI/Créd.'));
        await tester.pumpAndSettle();
        expect(find.text('Préstamo Personal (quincenal)'), findsOneWidget);
      },
    );
  });
}
