import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../models/transaction.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import 'category_icons.dart';
import 'formatters.dart';
import 'transaction_form_sheet.dart';

/// Reusable searchable & filterable transaction list with smart filter chips
/// tailored to the account type (TDC/Préstamo, Débito, Ahorro/Inversión).
class TransactionFilterList extends StatefulWidget {
  final List<FinanceTransaction> transactions;
  final AccountType? accountType;
  final AccountType? Function(FinanceTransaction)? accountTypeResolver;
  final String emptyLabel;
  final bool showAccountName;

  const TransactionFilterList({
    super.key,
    required this.transactions,
    this.accountType,
    this.accountTypeResolver,
    this.emptyLabel = 'Sin movimientos registrados aún.',
    this.showAccountName = false,
  });

  @override
  State<TransactionFilterList> createState() => _TransactionFilterListState();
}

class _TransactionFilterListState extends State<TransactionFilterList> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final GlobalKey _searchSectionKey = GlobalKey();
  String _query = '';
  String _filter = 'Todos';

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

  List<String> get _filters {
    final t = widget.accountType;
    if (t != null && t.isDebt) {
      return const [
        'Todos',
        'Compras',
        'Pagos / Abonos',
        'Reembolsos',
        'Suscripciones',
      ];
    }
    if (t != null && t.isInvestmentOrSavings) {
      return const ['Todos', 'Depósitos', 'Retiros', 'Rendimientos'];
    }
    return const [
      'Todos',
      'Compras',
      'Transferencias',
      'Nómina',
      'Pagos',
      'Depósitos',
    ];
  }

  /// True when a transaction represents a payment/abono/refund that reduces debt
  /// or adds credit balance in favor on a TDC/loan account.
  bool _isDebtCreditOrRefund(FinanceTransaction tx) {
    if (tx.type == TransactionType.creditPayment ||
        tx.type == TransactionType.income ||
        tx.type == TransactionType.interestYield) {
      return true;
    }
    final titleLow = tx.title.toLowerCase();
    final catLow = tx.category.toLowerCase();
    return catLow == 'pago de tarjeta' ||
        catLow == 'pago de crédito' ||
        catLow == 'reembolso' ||
        catLow == 'cashback' ||
        titleLow.contains('pago por spei') ||
        titleLow.contains('pago por transferencia') ||
        titleLow.contains('pago recibido') ||
        titleLow.contains('reembolso') ||
        titleLow.contains('bonificaci') ||
        titleLow.contains('cashback');
  }

  bool _isRefundOrCashback(FinanceTransaction tx) {
    final titleLow = tx.title.toLowerCase();
    final catLow = tx.category.toLowerCase();
    return catLow == 'reembolso' ||
        catLow == 'cashback' ||
        titleLow.contains('reembolso') ||
        titleLow.contains('bonificaci') ||
        titleLow.contains('cashback') ||
        titleLow.contains('devoluci');
  }

  AccountType? _resolveAccountType(
    FinanceTransaction tx,
    FinanceProvider provider,
  ) {
    return widget.accountTypeResolver?.call(tx) ??
        widget.accountType ??
        provider.accountById(tx.accountId)?.type;
  }

  bool _isPositiveDisplay(FinanceTransaction tx, {AccountType? resolvedType}) {
    final type = resolvedType ?? widget.accountType;
    if (type != null && type.isDebt) {
      return _isDebtCreditOrRefund(tx);
    }
    return tx.type == TransactionType.income ||
        tx.type == TransactionType.interestYield;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final hide = provider.hideBalances;
    final filters = _filters;
    if (!filters.contains(_filter)) {
      _filter = 'Todos';
    }

    if (widget.transactions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Text(
            widget.emptyLabel,
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    final q = _query.toLowerCase();
    final filtered = widget.transactions.where((tx) {
      final txType = _resolveAccountType(tx, provider);
      final txIsDebt = txType?.isDebt ?? false;
      final catLow = tx.category.toLowerCase();
      final matchesFilter = switch (_filter) {
        'Compras' =>
          txIsDebt
              ? !_isDebtCreditOrRefund(tx)
              : (tx.type == TransactionType.expense &&
                    catLow != 'transferencia' &&
                    catLow != 'pago de tarjeta' &&
                    catLow != 'pago de crédito'),
        'Pagos / Abonos' =>
          _isDebtCreditOrRefund(tx) && !_isRefundOrCashback(tx),
        'Reembolsos' => _isRefundOrCashback(tx),
        'Suscripciones' => catLow == 'suscripciones',
        'Transferencias' =>
          tx.type == TransactionType.transfer || catLow == 'transferencia',
        'Rendimientos' =>
          tx.type == TransactionType.interestYield ||
              catLow == 'rendimientos' ||
              catLow == 'ahorro / inversión',
        'Depósitos' =>
          (tx.type == TransactionType.income && catLow != 'rendimientos') ||
              (tx.type == TransactionType.transfer &&
                  tx.title.toLowerCase().contains('→')),
        'Retiros' => tx.type == TransactionType.expense,
        'Nómina' => catLow == 'nómina',
        'Pagos' =>
          tx.type == TransactionType.creditPayment ||
              catLow == 'pago de tarjeta' ||
              catLow == 'pago de crédito',
        _ => true,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return tx.title.toLowerCase().contains(q) ||
          catLow.contains(q) ||
          tx.amount.toStringAsFixed(2).contains(q) ||
          tx.notes.toLowerCase().contains(q);
    }).toList();

    final netSum = filtered.fold<double>(0.0, (sum, tx) {
      final txType = _resolveAccountType(tx, provider);
      final pos = _isPositiveDisplay(tx, resolvedType: txType);
      return sum + (pos ? tx.amount : -tx.amount);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: _searchSectionKey,
          controller: _searchCtrl,
          focusNode: _searchFocusNode,
          scrollPadding: EdgeInsets.zero,
          textInputAction: TextInputAction.search,
          onTap: _scrollSearchToTop,
          onSubmitted: (_) {
            _searchFocusNode.unfocus();
            _scrollSearchToTop();
          },
          onChanged: (v) => setState(() => _query = v.trim()),
          style: const TextStyle(fontSize: 13.5),
          decoration: InputDecoration(
            hintText: 'Buscar comercio, categoría o monto...',
            prefixIcon: Icon(
              Icons.search_rounded,
              size: 19,
              color: AppColors.textMuted,
            ),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppColors.textMuted,
                    ),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                  )
                : null,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(filters.length, (idx) {
              final opt = filters[idx];
              final selected = _filter == opt;
              return Padding(
                padding: EdgeInsets.only(
                  right: idx < filters.length - 1 ? 6 : 0,
                ),
                child: ChoiceChip(
                  label: Text(
                    opt,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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
                    color: selected ? AppColors.primary : AppColors.border,
                  ),
                  onSelected: (_) => setState(() => _filter = opt),
                ),
              );
            }),
          ),
        ),
        if (_filter != 'Todos' || _query.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  '${filtered.length} ${filtered.length == 1 ? 'movimiento' : 'movimientos'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Subtotal: ${hide ? '••••••' : '${netSum >= 0 ? '+' : ''}${Formatters.mxn(netSum)}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: netSum >= 0 ? AppColors.green : AppColors.red,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: filtered.isEmpty
              ? Padding(
                  key: ValueKey('empty_${_filter}_$q'),
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: Text(
                      'Sin movimientos en "$_filter"${q.isNotEmpty ? ' para "$q"' : ''}.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                )
              : Column(
                  key: ValueKey('list_${_filter}_${q}_${filtered.length}'),
                  children: filtered.map((tx) {
                    final txType = _resolveAccountType(tx, provider);
                    final txIsDebt = txType?.isDebt ?? false;
                    final snapshot = provider.balanceSnapshotFor(tx);
                    final isPositive =
                        tx.type == TransactionType.transfer &&
                            snapshot != null &&
                            snapshot.delta != 0
                        ? (txIsDebt ? snapshot.delta < 0 : snapshot.delta > 0)
                        : _isPositiveDisplay(tx, resolvedType: txType);
                    final accName = widget.showAccountName
                        ? provider.accountById(tx.accountId)?.name
                        : null;
                    final displayCategory =
                        txIsDebt &&
                            _isDebtCreditOrRefund(tx) &&
                            tx.category.toLowerCase() == 'transferencia'
                        ? 'Pago de Tarjeta'
                        : tx.category;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CategoryAvatar(
                          category: displayCategory,
                          size: 40,
                        ),
                        title: Text(
                          tx.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${accName != null ? '$accName • ' : ''}$displayCategory • ${Formatters.shortDate(tx.date)}',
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
                                hide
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
                        trailing: Text(
                          hide
                              ? '••••••'
                              : '${isPositive ? '+' : '-'}${Formatters.mxn(tx.amount)}',
                          style: TextStyle(
                            color: isPositive ? AppColors.green : AppColors.red,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        onTap: () =>
                            TransactionFormSheet.show(context, existing: tx),
                      ),
                    );
                  }).toList(),
                ),
        ),
        if (_searchFocusNode.hasFocus || _query.isNotEmpty)
          const SizedBox(height: 240),
      ],
    );
  }
}
