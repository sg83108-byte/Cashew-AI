import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:flutter/material.dart' show DateTimeRange;

// Gathers a compact, currency-aware summary of the user's spending over a
// date range and formats it into a small text block that can be sent to an
// LLM. We intentionally send aggregated category totals (not raw
// per-transaction data) so the prompt stays small regardless of how many
// transactions exist.

class SpendingSummaryData {
  final double totalExpense;
  final double totalIncome;
  final List<MapEntry<String, double>> expenseByCategory; // name -> amount (abs)
  final List<MapEntry<String, double>> incomeByCategory; // name -> amount (abs)
  final int transactionCount;
  final DateTimeRange range;

  SpendingSummaryData({
    required this.totalExpense,
    required this.totalIncome,
    required this.expenseByCategory,
    required this.incomeByCategory,
    required this.transactionCount,
    required this.range,
  });

  bool get isEmpty => transactionCount <= 0;
}

// Fetches category totals for [range] and splits them into expense/income
// buckets sorted from largest to smallest. Reuses the same database query and
// post-processing helper the rest of the app uses for time-range spending.
Future<SpendingSummaryData> getSpendingSummaryData({
  required AllWallets allWallets,
  required DateTimeRange range,
}) async {
  final List<CategoryWithTotal> data = await database
      .watchTotalSpentInEachCategoryInTimeRangeFromCategories(
        allWallets: allWallets,
        start: range.start,
        end: range.end,
        categoryFks: null,
        categoryFksExclude: null,
        budgetTransactionFilters: null,
        memberTransactionFilters: null,
        countUnassignedTransactions: true,
        includeAllSubCategories: false,
      )
      .first;

  double totalExpense = 0;
  double totalIncome = 0;
  int transactionCount = 0;
  final Map<String, double> expenseByCategory = {};
  final Map<String, double> incomeByCategory = {};

  for (final CategoryWithTotal c in data) {
    // Only main categories carry the aggregated total (subcategories are
    // rolled into their parent by the query above).
    if (c.category.mainCategoryPk != null) continue;
    transactionCount += c.transactionCount;
    if (c.total < 0) {
      expenseByCategory[c.category.name] =
          (expenseByCategory[c.category.name] ?? 0) + c.total.abs();
      totalExpense += c.total.abs();
    } else if (c.total > 0) {
      incomeByCategory[c.category.name] =
          (incomeByCategory[c.category.name] ?? 0) + c.total;
      totalIncome += c.total;
    }
  }

  List<MapEntry<String, double>> sortDescending(Map<String, double> m) {
    final entries = m.entries.toList();
    entries.sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  return SpendingSummaryData(
    totalExpense: totalExpense,
    totalIncome: totalIncome,
    expenseByCategory: sortDescending(expenseByCategory),
    incomeByCategory: sortDescending(incomeByCategory),
    transactionCount: transactionCount,
    range: range,
  );
}

// Builds the compact text block describing the user's spending that is passed
// to the LLM as context. Caps the number of category line items so the prompt
// stays small even for users with many categories.
String buildSummaryPromptData(
  AllWallets allWallets,
  SpendingSummaryData data, {
  int maxCategories = 12,
}) {
  String money(double amount) => convertToMoney(allWallets, amount);

  final buffer = StringBuffer();
  buffer.writeln(
      "Period: ${data.range.start.toString().split(' ')[0]} to ${data.range.end.toString().split(' ')[0]}");
  buffer.writeln("Total spent: ${money(data.totalExpense)}");
  buffer.writeln("Total income: ${money(data.totalIncome)}");
  buffer.writeln(
      "Net: ${money(data.totalIncome - data.totalExpense)}");
  buffer.writeln("Number of transactions: ${data.transactionCount}");

  if (data.expenseByCategory.isNotEmpty) {
    buffer.writeln("");
    buffer.writeln("Spending by category (largest first):");
    for (final e in data.expenseByCategory.take(maxCategories)) {
      final pct = data.totalExpense > 0
          ? (e.value / data.totalExpense * 100).toStringAsFixed(0)
          : "0";
      buffer.writeln("- ${e.key}: ${money(e.value)} ($pct%)");
    }
  }

  if (data.incomeByCategory.isNotEmpty) {
    buffer.writeln("");
    buffer.writeln("Income by category (largest first):");
    for (final e in data.incomeByCategory.take(maxCategories)) {
      buffer.writeln("- ${e.key}: ${money(e.value)}");
    }
  }

  return buffer.toString();
}
