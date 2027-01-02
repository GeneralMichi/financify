import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../models/transaction.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/account_card_widget.dart';
import '../widgets/account_form_sheet.dart';
import '../widgets/bank_ecosystem_card_widget.dart';
import '../widgets/bank_emblem.dart';
import '../widgets/category_icons.dart';
import '../widgets/formatters.dart';
import '../widgets/statement_import_sheet.dart';
import '../widgets/transaction_form_sheet.dart';
import 'account_detail_pager_screen.dart';
import 'bank_ecosystem_detail_screen.dart';
import 'profile_settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PageController _pageController = PageController(viewportFraction: 0.9);
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final GlobalKey _searchSectionKey = GlobalKey();
  int _selectedCardIndex = 0;
  String _searchQuery = '';
  String _txFilter = 'Todos';
  bool _showPreviousMonth = false;

  static const List<String> _filterOptions = [
    'Todos',
    'Compras',
    'Transferencias',
    'Rendimientos',
    'Nómina',
    'Pagos',
  ];

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(() {
      if (_searchFocusNode.hasFocus) {
        _scrollSearchToTop();
      }
      if (mounted) setState(() {});
    });
  }

  void _scrollSearchToTop() {
    void doScroll() {
      if (!mounted) return;
      final ctx = _searchSectionKey.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.0,
          alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => doScroll());
    Future<void>.delayed(const Duration(milliseconds: 380), doScroll);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  DateTime get _summaryMonth {
    final now = DateTime.now();
    return _showPreviousMonth
        ? DateTime(now.year, now.month - 1, 1)
        : DateTime(now.year, now.month, 1);
  }

  void _showTransactionsDrillDown(
    BuildContext context, {
    required String title,
    required List<FinanceTransaction> items,
    required Color accentColor,
    required bool isPositive,
  }) {
    final provider = context.read<FinanceProvider>();
    final hidden = provider.hideBalances;
    final total = items.fold<double>(0.0, (s, t) => s + t.amount);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${items.length} ${items.length == 1 ? 'movimiento' : 'movimientos'} • Total: ${Formatters.mxnMaybeHidden(total, hidden)}',
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        'Sin movimientos en este periodo.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final tx = items[i];
                        final acc = provider.accountById(tx.accountId);
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            Navigator.pop(ctx);
                            TransactionFormSheet.show(context, existing: tx);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                CategoryAvatar(category: tx.category, size: 38),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tx.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: AppColors.textPrimary,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      Text(
                                        '${acc?.name ?? 'Cuenta'} • ${tx.category} • ${Formatters.shortDate(tx.date)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  hidden
                                      ? '••••'
                                      : '${isPositive ? '+' : '-'}${Formatters.mxn(tx.amount)}',
                                  style: TextStyle(
                                    color: accentColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAccountsDrillDown(
    BuildContext context, {
    required String title,
    required List<Account> accounts,
    required Color accentColor,
  }) {
    final hidden = context.read<FinanceProvider>().hideBalances;
    final total = accounts.fold<double>(0.0, (s, a) => s + a.balance);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${accounts.length} ${accounts.length == 1 ? 'cuenta' : 'cuentas'} • Total: ${Formatters.mxnMaybeHidden(total, hidden)}',
                          style: TextStyle(
                            color: accentColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (accounts.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'No tienes cuentas registradas en esta categoría.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.55,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: accounts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final acc = accounts[i];
                      final grad = CardStyles.gradientFor(acc);
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          Navigator.pop(ctx);
                          _openAccountDetail(context, acc);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 26,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(colors: grad),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      acc.name,
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      ),
                                    ),
                                    Text(
                                      acc.type.isDebt
                                          ? 'Límite: ${Formatters.mxnMaybeHidden(acc.creditLimit, hidden)} • Pago día ${acc.paymentDueDay}'
                                          : acc.type.isInvestmentOrSavings
                                          ? 'Tasa anual: ${acc.annualInterestRate.toStringAsFixed(1)}%'
                                          : acc.type.label,
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                Formatters.mxnMaybeHidden(acc.balance, hidden),
                                style: TextStyle(
                                  color: accentColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: AppColors.textMuted,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<FlSpot> _trendSpotsForGroup(
    BankEcosystemGroup group,
    FinanceProvider provider,
    List<FinanceTransaction> txs,
  ) {
    final ecoIds = <String>{};
    for (final acc in group.accounts) {
      ecoIds.add(acc.id);
      for (final sub in provider.subAccountsFor(acc.id)) {
        ecoIds.add(sub.id);
      }
    }
    final ecoTxs = txs.where((t) => ecoIds.contains(t.accountId)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    final currentVal = group.totalAssets > 0 && group.totalDebt > 0
        ? (group.totalAssets - group.totalDebt).abs()
        : (group.totalDebt > 0 ? group.totalDebt : group.totalAssets);

    if (ecoTxs.isEmpty) {
      return [
        FlSpot(0, currentVal * 0.92),
        FlSpot(1, currentVal * 0.95),
        FlSpot(2, currentVal * 0.94),
        FlSpot(3, currentVal * 0.98),
        FlSpot(4, currentVal * 0.97),
        FlSpot(5, currentVal),
      ];
    }

    var running = currentVal;
    final reversedPoints = <double>[running];
    for (final tx in ecoTxs.reversed.take(5)) {
      final isPositive =
          tx.type == TransactionType.income ||
          tx.type == TransactionType.interestYield ||
          tx.type == TransactionType.creditPayment;
      if (isPositive) {
        running = (running - tx.amount).clamp(0.0, double.infinity);
      } else {
        running += tx.amount;
      }
      reversedPoints.add(running);
    }
    final chronological = reversedPoints.reversed.toList();
    return List.generate(
      chronological.length,
      (i) => FlSpot(i.toDouble(), chronological[i]),
    );
  }

  List<FlSpot> _trendSpotsForAccount(
    Account account,
    List<FinanceTransaction> txs,
  ) {
    final accountTxs = txs.where((t) => t.accountId == account.id).toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    if (accountTxs.isEmpty) {
      final b = account.balance;
      return [
        FlSpot(0, b * 0.92),
        FlSpot(1, b * 0.95),
        FlSpot(2, b * 0.94),
        FlSpot(3, b * 0.98),
        FlSpot(4, b * 0.97),
        FlSpot(5, b),
      ];
    }

    var running = account.balance;
    final reversedPoints = <double>[running];
    for (final tx in accountTxs.reversed.take(5)) {
      if (tx.type == TransactionType.income ||
          tx.type == TransactionType.interestYield) {
        running = (running - tx.amount).clamp(0.0, double.infinity);
      } else {
        running += tx.amount;
      }
      reversedPoints.add(running);
    }

    final ordered = reversedPoints.reversed.toList();
    return List.generate(
      ordered.length,
      (i) => FlSpot(i.toDouble(), ordered[i]),
    );
  }

  void _openAccountDetail(BuildContext context, Account account) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AccountDetailPagerScreen(initialAccountId: account.id),
      ),
    );
  }

  Future<void> _showReorderCardsSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer<FinanceProvider>(
        builder: (ctx, provider, _) {
          final accounts = provider.topLevelAccounts;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Ordenar tarjetas',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Listo'),
                      ),
                    ],
                  ),
                  Text(
                    'Mantén presionado y arrastra para cambiar el orden en Inicio y Mis Cuentas.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.55,
                    ),
                    child: ReorderableListView.builder(
                      shrinkWrap: true,
                      itemCount: accounts.length,
                      onReorderItem: (oldIndex, newIndex) async {
                        await provider.reorderTopLevelAccounts(
                          oldIndex,
                          newIndex,
                        );
                        if (mounted) {
                          setState(() => _selectedCardIndex = 0);
                          if (_pageController.hasClients) {
                            _pageController.jumpToPage(0);
                          }
                        }
                      },
                      itemBuilder: (ctx, i) {
                        final acc = accounts[i];
                        final subs = provider.subAccountsFor(acc.id);
                        final displayBal = provider.consolidatedBalanceFor(acc);
                        final subSuffix = subs.isNotEmpty
                            ? ' (${subs.length} ${subs.length == 1 ? 'apartado' : 'apartados'})'
                            : '';
                        return Padding(
                          key: ValueKey(acc.id),
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: AppColors.surfaceElevated,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(color: AppColors.border),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              leading: BankEmblem(
                                institution: acc.institution,
                                fallbackName: acc.name,
                                size: 38,
                              ),
                              title: Text(
                                acc.name,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                '${acc.type.label} • ${Formatters.mxnMaybeHidden(displayBal, provider.hideBalances)}$subSuffix',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              trailing: Icon(
                                Icons.drag_handle_rounded,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final accounts = provider.accounts;
    final carouselAccounts = provider.topLevelAccounts;
    final transactions = provider.transactions;
    final hidden = provider.hideBalances;

    final groups = provider.bankEcosystemGroups;
    final safeIndex = groups.isEmpty
        ? 0
        : _selectedCardIndex.clamp(0, groups.length - 1);
    final selectedGroup = groups.isNotEmpty ? groups[safeIndex] : null;
    final selectedAccount = selectedGroup?.accounts.first;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Row(
          children: [
            Icon(Icons.trending_up_rounded, color: AppColors.primary, size: 22),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'Financify',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(
              hidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: hidden ? AppColors.primary : null,
            ),
            tooltip: hidden ? 'Mostrar saldos' : 'Ocultar saldos (Privacidad)',
            onPressed: () => provider.toggleHideBalances(),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: 'Subir estado de cuenta (PDF/CSV)',
            onPressed: () => StatementImportSheet.show(context),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_circle_outline_rounded),
            tooltip: 'Registrar movimiento manual',
            onPressed: () => TransactionFormSheet.show(context),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Builder(
              builder: (_) {
                final avatarPath = provider.userAvatarPath;
                final hasValidAvatar =
                    avatarPath != null && File(avatarPath).existsSync();
                return CircleAvatar(
                  radius: 15,
                  backgroundColor: AppColors.surfaceElevated,
                  backgroundImage: hasValidAvatar
                      ? FileImage(File(avatarPath))
                      : null,
                  onBackgroundImageError: hasValidAvatar ? (_, _) {} : null,
                  child: !hasValidAvatar
                      ? Icon(
                          Icons.person_outline_rounded,
                          color: AppColors.primary,
                          size: 18,
                        )
                      : null,
                );
              },
            ),
            tooltip: 'Perfil y Ajustes',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ProfileSettingsScreen(),
                ),
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<FinanceProvider>().refreshData(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 28),
          children: [
            const SizedBox(height: 8),
            if (provider.hasLegacySampleData)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.cleaning_services_outlined,
                        color: AppColors.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Tienes datos de ejemplo precargados de una versión anterior.',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => provider.clearLegacySampleData(),
                        child: const Text('Limpiar'),
                      ),
                    ],
                  ),
                ),
              ),
            if (accounts.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        color: AppColors.primary,
                        size: 40,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Tu espacio financiero está limpio',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Agrega tu primera cuenta o sube un estado de cuenta PDF/CSV para calcular automáticamente tus pagos.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () => AccountFormSheet.show(context),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Agregar mi primera cuenta'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: BorderSide(color: AppColors.primary),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => StatementImportSheet.show(context),
                        icon: const Icon(Icons.upload_file_rounded),
                        label: const Text('Subir estado de cuenta (PDF / CSV)'),
                      ),
                    ],
                  ),
                ),
              ),
            // 1. Swipeable account carousel (top-level accounts; sub-accounts appear inside parent)
            if (groups.isNotEmpty) ...[
              SizedBox(
                height:
                    208.0 +
                    (MediaQuery.textScalerOf(context)
                                .scale(1.0)
                                .clamp(1.0, 1.6) -
                            1.0) *
                        84.0,
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: groups.length,
                  onPageChanged: (i) => setState(() => _selectedCardIndex = i),
                  itemBuilder: (context, index) {
                    final group = groups[index];
                    if (group.isMultiProduct) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: BankEcosystemCardWidget(
                          group: group,
                          provider: provider,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => BankEcosystemDetailScreen(
                                  bankKey: group.bankKey,
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    }
                    final acc = group.accounts.first;
                    final subs = provider.subAccountsFor(acc.id);
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: AccountCardWidget(
                        account: acc,
                        displayBalanceOverride: subs.isNotEmpty
                            ? provider.consolidatedBalanceFor(acc)
                            : null,
                        subAccountCount: subs.length,
                        onTap: () => _openAccountDetail(context, acc),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const SizedBox(width: 72),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(
                          groups.length,
                          (i) => AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            height: 6,
                            width: i == safeIndex ? 20 : 6,
                            decoration: BoxDecoration(
                              color: i == safeIndex
                                  ? AppColors.primary
                                  : AppColors.border,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (carouselAccounts.length > 1)
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _showReorderCardsSheet(context),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.swap_vert_rounded,
                                size: 16,
                                color: AppColors.primary,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Ordenar',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 72),
                  ],
                ),
              ),
            ],

            // 2. Smooth balance/trend line chart for selected account
            if (selectedAccount != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Flujo Mensual',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  selectedGroup != null &&
                                          selectedGroup.isMultiProduct
                                      ? 'Tendencia de ${cleanEcosystemBankName(selectedGroup.bankName)}'
                                      : 'Tendencia de ${selectedAccount.name}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Builder(
                            builder: (_) {
                              final isMulti =
                                  selectedGroup != null &&
                                  selectedGroup.isMultiProduct;
                              final isTrendDebt = isMulti
                                  ? (selectedGroup.totalAssets -
                                            selectedGroup.totalDebt) <
                                        0
                                  : (selectedAccount.type.isDebt &&
                                        !selectedAccount.hasCreditFavorBalance);
                              final trendAmount = isMulti
                                  ? (selectedGroup.totalAssets > 0 &&
                                            selectedGroup.totalDebt > 0
                                        ? (selectedGroup.totalAssets -
                                                  selectedGroup.totalDebt)
                                              .abs()
                                        : (selectedGroup.totalDebt > 0
                                              ? selectedGroup.totalDebt
                                              : selectedGroup.totalAssets))
                                  : (selectedAccount.hasCreditFavorBalance
                                        ? selectedAccount.creditFavorAmount
                                        : provider.consolidatedBalanceFor(
                                            selectedAccount,
                                          ));
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    Formatters.mxnMaybeHidden(
                                      trendAmount,
                                      hidden,
                                    ),
                                    style: TextStyle(
                                      color: isTrendDebt
                                          ? AppColors.textPrimary
                                          : AppColors.green,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  if (isTrendDebt)
                                    Text(
                                      isMulti ? 'Deuda neta' : 'Deuda',
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 10,
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 125,
                        child: LineChart(
                          LineChartData(
                            gridData: const FlGridData(show: false),
                            titlesData: const FlTitlesData(show: false),
                            borderData: FlBorderData(show: false),
                            lineBarsData: [
                              LineChartBarData(
                                spots:
                                    selectedGroup != null &&
                                        selectedGroup.isMultiProduct
                                    ? _trendSpotsForGroup(
                                        selectedGroup,
                                        provider,
                                        transactions,
                                      )
                                    : _trendSpotsForAccount(
                                        selectedAccount,
                                        transactions,
                                      ),
                                isCurved: true,
                                curveSmoothness: 0.35,
                                color: AppColors.green,
                                barWidth: 3,
                                dotData: const FlDotData(show: false),
                                belowBarData: BarAreaData(
                                  show: true,
                                  gradient: LinearGradient(
                                    colors: [
                                      AppColors.green.withValues(alpha: 0.28),
                                      AppColors.green.withValues(alpha: 0.0),
                                    ],
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // 3. 4-block monthly summary with Este mes / Mes pasado toggle & clickable drill-downs
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Builder(
                builder: (_) {
                  final month = _summaryMonth;
                  final monthLabel = _showPreviousMonth
                      ? 'mes pasado'
                      : 'este mes';
                  final monthIncome =
                      provider.sumForMonth(TransactionType.income, month) +
                      provider.sumForMonth(
                        TransactionType.interestYield,
                        month,
                      );
                  final monthExpense = provider.sumForMonth(
                    TransactionType.expense,
                    month,
                  );
                  return Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Resumen rápido',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            flex: 2,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ChoiceChip(
                                    label: Text(
                                      'Este mes',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: !_showPreviousMonth
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: !_showPreviousMonth
                                            ? AppColors.onPrimary
                                            : AppColors.textSecondary,
                                      ),
                                    ),
                                    selected: !_showPreviousMonth,
                                    showCheckmark: false,
                                    visualDensity: VisualDensity.compact,
                                    selectedColor: AppColors.primary,
                                    backgroundColor: AppColors.surface,
                                    side: BorderSide(
                                      color: !_showPreviousMonth
                                          ? AppColors.primary
                                          : AppColors.border,
                                    ),
                                    onSelected: (_) => setState(
                                      () => _showPreviousMonth = false,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  ChoiceChip(
                                    label: Text(
                                      'Mes pasado',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: _showPreviousMonth
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: _showPreviousMonth
                                            ? AppColors.onPrimary
                                            : AppColors.textSecondary,
                                      ),
                                    ),
                                    selected: _showPreviousMonth,
                                    showCheckmark: false,
                                    visualDensity: VisualDensity.compact,
                                    selectedColor: AppColors.primary,
                                    backgroundColor: AppColors.surface,
                                    side: BorderSide(
                                      color: _showPreviousMonth
                                          ? AppColors.primary
                                          : AppColors.border,
                                    ),
                                    onSelected: (_) => setState(
                                      () => _showPreviousMonth = true,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      GridView(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          mainAxisExtent:
                              92.0 +
                              (MediaQuery.textScalerOf(context)
                                          .scale(1.0)
                                          .clamp(1.0, 1.6) -
                                      1.0) *
                                  36.0,
                        ),
                        children: [
                          _SummaryBlock(
                            label: 'Ingresos ($monthLabel)',
                            amount: Formatters.mxnMaybeHidden(
                              monthIncome,
                              hidden,
                            ),
                            icon: Icons.arrow_downward_rounded,
                            color: AppColors.green,
                            onTap: () {
                              final items = transactions
                                  .where(
                                    (t) =>
                                        t.date.year == month.year &&
                                        t.date.month == month.month &&
                                        !provider.isOwnInternalTransfer(t) &&
                                        (t.type == TransactionType.income ||
                                            t.type ==
                                                TransactionType.interestYield),
                                  )
                                  .toList();
                              _showTransactionsDrillDown(
                                context,
                                title: 'Ingresos ($monthLabel)',
                                items: items,
                                accentColor: AppColors.green,
                                isPositive: true,
                              );
                            },
                          ),
                          _SummaryBlock(
                            label: 'Egresos ($monthLabel)',
                            amount: Formatters.mxnMaybeHidden(
                              monthExpense,
                              hidden,
                            ),
                            icon: Icons.arrow_upward_rounded,
                            color: AppColors.red,
                            onTap: () {
                              final items = transactions
                                  .where(
                                    (t) =>
                                        t.date.year == month.year &&
                                        t.date.month == month.month &&
                                        !provider.isOwnInternalTransfer(t) &&
                                        t.type == TransactionType.expense,
                                  )
                                  .toList();
                              _showTransactionsDrillDown(
                                context,
                                title: 'Egresos ($monthLabel)',
                                items: items,
                                accentColor: AppColors.red,
                                isPositive: false,
                              );
                            },
                          ),
                          _SummaryBlock(
                            label: 'Créditos',
                            amount: Formatters.mxnMaybeHidden(
                              provider.totalDebt,
                              hidden,
                            ),
                            icon: Icons.credit_card_rounded,
                            color: AppColors.amber,
                            onTap: () {
                              _showAccountsDrillDown(
                                context,
                                title: 'Créditos y Tarjetas',
                                accounts: accounts
                                    .where((a) => a.type.isDebt)
                                    .toList(),
                                accentColor: AppColors.amber,
                              );
                            },
                          ),
                          _SummaryBlock(
                            label: 'Ahorros / Inv.',
                            amount: Formatters.mxnMaybeHidden(
                              provider.totalSavingsAndInvestments,
                              hidden,
                            ),
                            icon: Icons.savings_outlined,
                            color: AppColors.primary,
                            onTap: () {
                              _showAccountsDrillDown(
                                context,
                                title: 'Ahorros e Inversiones',
                                accounts: accounts
                                    .where((a) => a.type.isInvestmentOrSavings)
                                    .toList(),
                                accentColor: AppColors.primary,
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),

            // 4. Recent history with search & category/type filter chips
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Historial Reciente',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Toca para editar',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (transactions.isNotEmpty) ...[
              Padding(
                key: _searchSectionKey,
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                child: TextField(
                  controller: _searchCtrl,
                  focusNode: _searchFocusNode,
                  scrollPadding: EdgeInsets.zero,
                  textInputAction: TextInputAction.search,
                  onTap: _scrollSearchToTop,
                  onSubmitted: (_) {
                    _searchFocusNode.unfocus();
                    _scrollSearchToTop();
                  },
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Buscar comercio, persona, categoría o monto...',
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: AppColors.textMuted,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: AppColors.textMuted,
                            ),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(_filterOptions.length, (idx) {
                    final opt = _filterOptions[idx];
                    final selected = _txFilter == opt;
                    return Padding(
                      padding: EdgeInsets.only(
                        right: idx < _filterOptions.length - 1 ? 8 : 0,
                      ),
                      child: ChoiceChip(
                        label: Text(
                          opt,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selected
                                ? AppColors.onPrimary
                                : AppColors.textSecondary,
                          ),
                        ),
                        selected: selected,
                        showCheckmark: false,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.surface,
                        side: BorderSide(
                          color: selected
                              ? AppColors.primary
                              : AppColors.border,
                        ),
                        onSelected: (_) => setState(() => _txFilter = opt),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Builder(
              builder: (_) {
                final q = _searchQuery.toLowerCase();
                final filtered = transactions.where((tx) {
                  final catLow = tx.category.toLowerCase();
                  final matchesFilter = switch (_txFilter) {
                    'Compras' =>
                      tx.type == TransactionType.expense &&
                          catLow != 'transferencia' &&
                          catLow != 'pago de tarjeta' &&
                          catLow != 'pago de crédito',
                    'Transferencias' =>
                      tx.type == TransactionType.transfer ||
                          catLow == 'transferencia',
                    'Rendimientos' =>
                      tx.type == TransactionType.interestYield ||
                          catLow == 'rendimientos' ||
                          catLow == 'ahorro / inversión',
                    'Nómina' =>
                      catLow == 'nómina' ||
                          (tx.type == TransactionType.income &&
                              catLow.contains('nómin')),
                    'Pagos' =>
                      tx.type == TransactionType.creditPayment ||
                          catLow == 'pago de tarjeta' ||
                          catLow == 'pago de crédito',
                    _ => true,
                  };
                  if (!matchesFilter) return false;
                  if (q.isEmpty) return true;
                  final accName =
                      (provider.accountById(tx.accountId)?.name ?? '')
                          .toLowerCase();
                  return tx.title.toLowerCase().contains(q) ||
                      catLow.contains(q) ||
                      accName.contains(q) ||
                      tx.amount.toStringAsFixed(2).contains(q) ||
                      tx.notes.toLowerCase().contains(q);
                }).toList();

                final visible = filtered
                    .take(q.isEmpty && _txFilter == 'Todos' ? 12 : 40)
                    .toList();

                return AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: visible.isEmpty
                      ? Padding(
                          key: ValueKey('empty_${_txFilter}_$q'),
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              transactions.isEmpty
                                  ? 'Aún no hay movimientos registrados.'
                                  : 'Sin movimientos en "$_txFilter"${q.isNotEmpty ? ' para "$q"' : ''}.',
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          ),
                        )
                      : Column(
                          key: ValueKey(
                            'list_${_txFilter}_${q}_${visible.length}',
                          ),
                          children: visible.map((tx) {
                            final acc = provider.accountById(tx.accountId);
                            final snapshot = provider.balanceSnapshotFor(tx);
                            final isDebt = acc?.type.isDebt ?? false;
                            final isPositive =
                                tx.type == TransactionType.transfer &&
                                    snapshot != null &&
                                    snapshot.delta != 0
                                ? (isDebt
                                      ? snapshot.delta < 0
                                      : snapshot.delta > 0)
                                : (tx.type == TransactionType.income ||
                                      tx.type == TransactionType.interestYield);
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => TransactionFormSheet.show(
                                  context,
                                  existing: tx,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    children: [
                                      CategoryAvatar(
                                        category: tx.category,
                                        size: 42,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              tx.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.textPrimary,
                                                fontSize: 14,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${acc?.name ?? 'Cuenta'} • ${tx.category} • ${Formatters.shortDate(tx.date)}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: AppColors.textSecondary,
                                                fontSize: 12,
                                              ),
                                            ),
                                            if (snapshot != null) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                hidden
                                                    ? '${snapshot.shortLabel}: •••• → ••••'
                                                    : '${snapshot.shortLabel}: ${Formatters.mxn(snapshot.displayBefore)} → ${Formatters.mxn(snapshot.displayAfter)}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: AppColors.textMuted,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        hidden
                                            ? '••••'
                                            : '${isPositive ? '+' : '-'}${Formatters.mxn(tx.amount)}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                          color: isPositive
                                              ? AppColors.green
                                              : AppColors.red,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                );
              },
            ),
            if (_searchFocusNode.hasFocus || _searchQuery.isNotEmpty)
              const SizedBox(height: 260),
          ],
        ),
      ),
    );
  }
}

class _SummaryBlock extends StatelessWidget {
  final String label;
  final String amount;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const _SummaryBlock({
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 15, color: color),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
              ],
            ),
            Text(
              amount,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
