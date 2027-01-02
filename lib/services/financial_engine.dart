import 'dart:math';

import '../models/account.dart';

class ProjectionPoint {
  final int month;
  final double balance;
  final double earnedInterest;

  const ProjectionPoint({
    required this.month,
    required this.balance,
    required this.earnedInterest,
  });
}

class DebtAllocationItem {
  final Account account;
  final double allocatedAmount;
  final double remainingBalance;
  final double estimatedMonthlyInterestSaved;

  const DebtAllocationItem({
    required this.account,
    required this.allocatedAmount,
    required this.remainingBalance,
    required this.estimatedMonthlyInterestSaved,
  });
}

class DebtPayoffSimulation {
  final String strategyName;
  final int monthsToPayoff;
  final double totalInterestPaid;
  final double totalPaid;
  final List<String> priorityOrder;

  const DebtPayoffSimulation({
    required this.strategyName,
    required this.monthsToPayoff,
    required this.totalInterestPaid,
    required this.totalPaid,
    required this.priorityOrder,
  });
}

/// Pure deterministic financial engine (Layer 1 of Hybrid AI).
/// Guarantees mathematically exact debt and yield calculations offline.
class FinancialEngine {
  /// Projects compound monthly growth for savings/Cetes investments.
  static List<ProjectionPoint> projectInvestmentGrowth({
    required double currentBalance,
    required double annualRatePercent,
    int months = 6,
    double monthlyContribution = 0,
  }) {
    final monthlyRate = (annualRatePercent / 100.0) / 12.0;
    final points = <ProjectionPoint>[
      ProjectionPoint(month: 0, balance: currentBalance, earnedInterest: 0),
    ];

    var runningBalance = currentBalance;
    var totalInterest = 0.0;

    for (var m = 1; m <= months; m++) {
      final interest = runningBalance * monthlyRate;
      totalInterest += interest;
      runningBalance += interest + monthlyContribution;
      points.add(
        ProjectionPoint(
          month: m,
          balance: runningBalance,
          earnedInterest: totalInterest,
        ),
      );
    }
    return points;
  }

  /// Allocates a one-time extra payment across debt accounts using Avalanche (highest rate first)
  /// or Snowball (smallest balance first).
  static List<DebtAllocationItem> allocateExtraMoney({
    required List<Account> accounts,
    required double extraAmount,
    bool avalanche = true,
  }) {
    final debts = accounts
        .where((a) => a.type.isDebt && a.balance > 0)
        .toList();

    if (debts.isEmpty || extraAmount <= 0) return [];

    if (avalanche) {
      debts.sort(
        (a, b) => b.annualInterestRate.compareTo(a.annualInterestRate),
      );
    } else {
      debts.sort((a, b) => a.balance.compareTo(b.balance));
    }

    var remainingExtra = extraAmount;
    final plan = <DebtAllocationItem>[];

    for (final debt in debts) {
      if (remainingExtra <= 0) break;
      final applied = min(debt.balance, remainingExtra);
      remainingExtra -= applied;
      final remainingDebt = max(0.0, debt.balance - applied);
      final monthlySaved = applied * ((debt.annualInterestRate / 100.0) / 12.0);
      plan.add(
        DebtAllocationItem(
          account: debt,
          allocatedAmount: applied,
          remainingBalance: remainingDebt,
          estimatedMonthlyInterestSaved: monthlySaved,
        ),
      );
    }
    return plan;
  }

  /// Simulates full payoff timeline comparing Avalanche vs Snowball with a recurring monthly extra budget.
  static DebtPayoffSimulation simulateDebtPayoff({
    required List<Account> accounts,
    required double monthlyExtraBudget,
    required bool avalanche,
  }) {
    final debts = accounts
        .where((a) => a.type.isDebt && a.balance > 0)
        .toList();

    if (debts.isEmpty) {
      return DebtPayoffSimulation(
        strategyName: avalanche ? 'Avalancha' : 'Bola de Nieve',
        monthsToPayoff: 0,
        totalInterestPaid: 0,
        totalPaid: 0,
        priorityOrder: const [],
      );
    }

    final ordered = List<Account>.from(debts);
    if (avalanche) {
      ordered.sort(
        (a, b) => b.annualInterestRate.compareTo(a.annualInterestRate),
      );
    } else {
      ordered.sort((a, b) => a.balance.compareTo(b.balance));
    }

    final balances = {for (final d in ordered) d.id: d.balance};
    final initialMonthlyMins = {
      for (final d in ordered) d.id: _monthlyMinimumFor(d, d.balance),
    };
    final totalMonthlyBudget =
        initialMonthlyMins.values.fold<double>(0.0, (s, v) => s + v) +
        max(0.0, monthlyExtraBudget);

    var months = 0;
    var totalInterest = 0.0;
    var totalPaid = 0.0;
    const maxMonths = 120;

    while (balances.values.any((b) => b > 0.01) && months < maxMonths) {
      months++;
      // 1. Accrue monthly interest
      for (final d in ordered) {
        final b = balances[d.id]!;
        if (b <= 0) continue;
        final monthlyInterest = b * ((d.annualInterestRate / 100.0) / 12.0);
        balances[d.id] = b + monthlyInterest;
        totalInterest += monthlyInterest;
      }

      // 2. Pay minimum payments first (frequency-adjusted for weekly/biweekly loans)
      var paidThisMonth = 0.0;
      for (final d in ordered) {
        final b = balances[d.id]!;
        if (b <= 0) continue;
        final minPay = _monthlyMinimumFor(d, b);
        final payment = min(b, minPay);
        balances[d.id] = b - payment;
        paidThisMonth += payment;
        totalPaid += payment;
      }

      // 3. Roll over freed minimums from paid-off debts + extra budget in priority order
      var extraPool = max(0.0, totalMonthlyBudget - paidThisMonth);
      for (final d in ordered) {
        if (extraPool <= 0) break;
        final b = balances[d.id]!;
        if (b <= 0) continue;
        final payment = min(b, extraPool);
        balances[d.id] = b - payment;
        extraPool -= payment;
        totalPaid += payment;
      }
    }

    return DebtPayoffSimulation(
      strategyName: avalanche
          ? 'Avalancha (mayor tasa primero)'
          : 'Bola de Nieve (menor saldo primero)',
      monthsToPayoff: months,
      totalInterestPaid: totalInterest,
      totalPaid: totalPaid,
      priorityOrder: ordered.map((d) => d.name).toList(),
    );
  }

  static double _monthlyMinimumFor(Account d, double currentBalance) {
    if (d.minimumPayment > 0) {
      if (d.type == AccountType.loan) {
        switch (d.paymentFrequency) {
          case LoanPaymentFrequency.weekly:
            return d.minimumPayment * (52.0 / 12.0);
          case LoanPaymentFrequency.biweekly:
            return d.minimumPayment * 2.0;
          case LoanPaymentFrequency.monthly:
            return d.minimumPayment;
        }
      }
      return d.minimumPayment;
    }
    return max(200.0, currentBalance * 0.05);
  }
}
