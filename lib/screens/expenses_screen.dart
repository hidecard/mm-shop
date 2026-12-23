import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// Quick-pick expense categories (free text is also allowed).
const _quickCategories = <String>[
  'ဆိုင်ငှားခ',
  'လစာ',
  'မီးဖိုး',
  'သယ်ယူပို့ဆောင်',
  'အခြား',
];

class _ExpensesData {
  final List<Expense> expenses;
  final Map<String, int> byCategory;
  const _ExpensesData(this.expenses, this.byCategory);

  int get monthTotal => byCategory.values.fold(0, (sum, v) => sum + v);
}

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  Future<_ExpensesData>? _future;
  int _seenRevision = -1;

  Future<_ExpensesData> _load(AppState state) async {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final results = await Future.wait<dynamic>([
      state.repo.listExpenses(from: monthStart, to: now, limit: 500),
      state.repo.expensesByCategory(monthStart, now),
    ]);
    return _ExpensesData(
      results[0] as List<Expense>,
      results[1] as Map<String, int>,
    );
  }

  void _reload(AppState state) => setState(() => _future = _load(state));

  Future<void> _addExpense(AppState state) async {
    final s = state.s;
    final category = TextEditingController();
    final amount = TextEditingController();
    final note = TextEditingController();
    var method = PaymentMethod.cash;
    final methods = PaymentMethod.values
        .where((m) => m != PaymentMethod.credit)
        .toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(s.addExpense),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final name in _quickCategories)
                        ChoiceChip(
                          label: Text(name),
                          selected: category.text.trim() == name,
                          onSelected: (_) =>
                              setLocal(() => category.text = name),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: category,
                    decoration: InputDecoration(
                      labelText: s.expenseCategory,
                      hintText: s.expenseCategoryHint,
                    ),
                    onChanged: (_) => setLocal(() {}),
                  ),
                  const SizedBox(height: 12),
                  NumberField(
                    controller: amount,
                    label: s.amount,
                    suffix: state.settings.currencyLabel,
                  ),
                  const SizedBox(height: 12),
                  Text(s.paymentMethod,
                      style: Theme.of(ctx).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in methods)
                        ChoiceChip(
                          label: Text(m.label(s.en)),
                          selected: method == m,
                          onSelected: (_) => setLocal(() => method = m),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: note,
                    decoration: InputDecoration(labelText: s.note),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(s.cancel)),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(s.save)),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final value = parseMmk(amount.text);
    if (category.text.trim().isEmpty) {
      showSnack(context, '${s.expenseCategory}: ${s.required}');
      return;
    }
    if (value == null || value <= 0) {
      showSnack(context, s.invalidNumber);
      return;
    }
    try {
      await state.repo.addExpense(
        category: category.text.trim(),
        amount: value,
        note: note.text.trim(),
        paymentMethod: method,
        actor: state.actor,
      );
      state.bump();
      if (mounted) showSnack(context, s.saved);
    } catch (e) {
      if (mounted) showSnack(context, '${s.error}: $e');
    }
  }

  Future<void> _deleteExpense(AppState state, Expense expense) async {
    final s = state.s;
    final ok = await confirmDialog(
      context,
      s: s,
      title: s.deleteConfirm,
      message:
          '${expense.category} · ${formatMmk(expense.amount, state.settings.currencyLabel)}',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await state.repo.deleteExpense(expense.id ?? 0, actor: state.actor);
      state.bump();
      if (mounted) showSnack(context, s.deleted);
    } catch (e) {
      if (mounted) showSnack(context, '${s.error}: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final label = state.settings.currencyLabel;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = _load(state);
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.expenses)),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(s.addExpense),
        onPressed: () => _addExpense(state),
      ),
      body: FutureBuilder<_ExpensesData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return ErrorRetry(
                s: s, error: snap.error!, onRetry: () => _reload(state));
          }
          final data = snap.data!;
          final categories = data.byCategory.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          return RefreshIndicator(
            onRefresh: () async => _reload(state),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SectionCard(
                  title: s.monthExpenses,
                  icon: Icons.payments_outlined,
                  child: Column(
                    children: [
                      InfoRow(
                        label: s.total,
                        bold: true,
                        value: MoneyText(data.monthTotal, label: label),
                      ),
                      if (categories.isNotEmpty) ...[
                        const Divider(),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(s.byCategory,
                              style:
                                  Theme.of(context).textTheme.titleSmall),
                        ),
                        for (final entry in categories)
                          InfoRow(
                            label: entry.key,
                            value: MoneyText(entry.value, label: label),
                          ),
                      ],
                    ],
                  ),
                ),
                SectionCard(
                  title: s.expenses,
                  icon: Icons.receipt_long_outlined,
                  child: data.expenses.isEmpty
                      ? Text(s.noData)
                      : Column(
                          children: [
                            for (final e in data.expenses)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading:
                                    const Icon(Icons.payments_outlined),
                                title: Row(
                                  children: [
                                    Flexible(child: Text(e.category)),
                                    if (e.isSample) ...[
                                      const SizedBox(width: 8),
                                      Chip(label: Text(s.sample)),
                                    ],
                                  ],
                                ),
                                subtitle: Text(
                                  [
                                    fmtDateTime(e.createdAt),
                                    e.paymentMethod.label(s.en),
                                    if (e.note.isNotEmpty) e.note,
                                    if (e.actor.isNotEmpty) e.actor,
                                  ].join(' · '),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    MoneyText(e.amount, label: label),
                                    if (state.isOwner)
                                      IconButton(
                                        tooltip: s.delete,
                                        icon:
                                            const Icon(Icons.delete_outline),
                                        constraints: const BoxConstraints(
                                            minWidth: 48, minHeight: 48),
                                        onPressed: () =>
                                            _deleteExpense(state, e),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 72),
              ],
            ),
          );
        },
      ),
    );
  }
}
