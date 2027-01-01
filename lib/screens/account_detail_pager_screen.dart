import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../state/finance_provider.dart';
import 'credit_card_detail_screen.dart';
import 'debit_account_detail_screen.dart';
import 'investment_detail_screen.dart';
import 'loan_detail_screen.dart';

/// Allows swiping left/right between all accounts while viewing account details.
class AccountDetailPagerScreen extends StatefulWidget {
  final String initialAccountId;

  const AccountDetailPagerScreen({super.key, required this.initialAccountId});

  @override
  State<AccountDetailPagerScreen> createState() =>
      _AccountDetailPagerScreenState();
}

class _AccountDetailPagerScreenState extends State<AccountDetailPagerScreen> {
  PageController? _controller;
  int _currentIndex = 0;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Widget _buildDetailFor(Account acc) {
    if (acc.type == AccountType.loan) {
      return LoanDetailScreen(accountId: acc.id);
    } else if (acc.type.isDebt) {
      return CreditCardDetailScreen(accountId: acc.id);
    } else if (acc.type.isInvestmentOrSavings) {
      return InvestmentDetailScreen(accountId: acc.id);
    } else {
      return DebitAccountDetailScreen(accountId: acc.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final topAccounts = provider.topLevelAccounts;
    final isTopLevel = topAccounts.any((a) => a.id == widget.initialAccountId);
    final accounts = isTopLevel ? topAccounts : provider.accounts;
    if (accounts.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('No hay cuentas disponibles.')),
      );
    }

    if (_controller == null) {
      final idx = accounts.indexWhere((a) => a.id == widget.initialAccountId);
      _currentIndex = idx >= 0 ? idx : 0;
      _controller = PageController(initialPage: _currentIndex);
    }

    return PageView.builder(
      controller: _controller,
      itemCount: accounts.length,
      onPageChanged: (i) => setState(() => _currentIndex = i),
      itemBuilder: (context, index) => _buildDetailFor(accounts[index]),
    );
  }
}
