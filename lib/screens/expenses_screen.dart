import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// Small inset on compact screens so dialogs stay usable at 320dp
/// (the default 40dp inset leaves only ~192dp of content there).
EdgeInsets _dialogInset(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 400
    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
    : const EdgeInsets.symmetric(horizontal: 40, vertical: 24);

/// Caps a trailing amount so a long MMK value can never push the
/// title out of the row; it scales down instead of overflowing.
Widget _moneyCap(Widget child, [double maxWidth = 140]) => ConstrainedBox(
  constraints: BoxConstraints(maxWidth: maxWidth),
  child: FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerRight,
    child: child,
  ),
);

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
  String? _category;
  DateTime? _from;
  DateTime? _to;
  List<String> _allCategories = [];
  int _seenRevision = -1;

  Future<_ExpensesData> _load(AppState state) async {
    final now = DateTime.now();
    final from = _from ?? DateTime(now.year, now.month, 1);
    final to = _to ?? now;
    _allCategories = await state.repo.expenseCategories();
    final results = await Future.wait<dynamic>([
      state.repo.listExpenses(from: from, to: to, category: _category),
      state.repo.expensesByCategory(from, to),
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
          insetPadding: _dialogInset(ctx),
          title: Text(s.addExpense),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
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
                          label: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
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
                  Text(
                    s.paymentMethod,
                    style: Theme.of(ctx).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in methods)
                        ChoiceChip(
                          label: Text(
                            m.label(s.en),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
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
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.save),
            ),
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
    if (!state.isOwner) return OwnerOnlyPage(title: s.expenses, s: s);
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = _load(state);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(s.expenses, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(s.addExpense, maxLines: 1, overflow: TextOverflow.ellipsis),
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
              s: s,
              error: snap.error!,
              onRetry: () => _reload(state),
            );
          }
          final data = snap.data!;
          final categories = data.byCategory.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: RefreshIndicator(
                onRefresh: () async => _reload(state),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    SectionCard(
                      title: s.dateRange,
                      icon: Icons.filter_alt_outlined,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<String?>(
                            isExpanded: true,
                            initialValue: _category,
                            decoration: InputDecoration(
                              labelText: s.expenseCategory,
                            ),
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text(s.allCategoriesFilter),
                              ),
                              for (final c in _allCategories)
                                DropdownMenuItem<String?>(
                                  value: c,
                                  child: Text(
                                    c,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              _category = v;
                              _reload(state);
                            },
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                icon: const Icon(Icons.calendar_month_outlined),
                                label: Text(
                                  _from == null ? s.startDate : fmtDate(_from!),
                                ),
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: _from ?? DateTime.now(),
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2100),
                                  );
                                  if (picked != null) {
                                    _from = picked;
                                    _reload(state);
                                  }
                                },
                              ),
                              OutlinedButton.icon(
                                icon: const Icon(Icons.calendar_month_outlined),
                                label: Text(
                                  _to == null ? s.endDate : fmtDate(_to!),
                                ),
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: _to ?? DateTime.now(),
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2100),
                                  );
                                  if (picked != null) {
                                    _to = picked;
                                    _reload(state);
                                  }
                                },
                              ),
                              if (_category != null ||
                                  _from != null ||
                                  _to != null)
                                TextButton(
                                  onPressed: () {
                                    _category = null;
                                    _from = null;
                                    _to = null;
                                    _reload(state);
                                  },
                                  child: Text(s.all),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SectionCard(
                      title: s.monthExpenses,
                      icon: Icons.payments_outlined,
                      child: Column(
                        children: [
                          InfoRow(
                            label: s.total,
                            bold: true,
                            value: _moneyCap(
                              MoneyText(data.monthTotal, label: label),
                            ),
                          ),
                          if (categories.isNotEmpty) ...[
                            const Divider(),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                s.byCategory,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            for (final entry in categories)
                              InfoRow(
                                label: entry.key,
                                value: _moneyCap(
                                  MoneyText(entry.value, label: label),
                                ),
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
                                    leading: const Icon(
                                      Icons.payments_outlined,
                                    ),
                                    title: Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            e.category,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (e.isSample) ...[
                                          const SizedBox(width: 8),
                                          SampleBadge(s.sample),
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
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _moneyCap(
                                          MoneyText(e.amount, label: label),
                                          110,
                                        ),
                                        if (state.isOwner)
                                          IconButton(
                                            tooltip: s.delete,
                                            icon: const Icon(
                                              Icons.delete_outline,
                                            ),
                                            constraints: const BoxConstraints(
                                              minWidth: 48,
                                              minHeight: 48,
                                            ),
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
              ),
            ),
          );
        },
      ),
    );
  }
}
