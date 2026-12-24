import 'package:flutter/material.dart';

import '../domain/credit.dart';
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

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _search = TextEditingController();
  List<Customer> _customers = [];
  Map<int, DateTime> _oldestCredit = {};
  bool _loading = true;
  Object? _error;
  int _seenRevision = -1;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load(AppState state) async {
    try {
      final customers = await state.repo.listCustomers();
      final oldest = <int, DateTime>{};
      for (final c in customers) {
        if (c.balance > 0 && c.id != null) {
          final entries = await state.repo.creditEntries(c.id!);
          // Oldest positive (credit taken) entry ages the debt.
          DateTime? first;
          for (final e in entries) {
            if (e.amount > 0 &&
                (first == null || e.createdAt.isBefore(first))) {
              first = e.createdAt;
            }
          }
          if (first != null) oldest[c.id!] = first;
        }
      }
      if (!mounted) return;
      setState(() {
        _customers = customers;
        _oldestCredit = oldest;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e;
        });
      }
    }
  }

  Future<void> _form(AppState state, Customer? existing) async {
    final s = state.s;
    final name = TextEditingController(text: existing?.name ?? '');
    final phone = TextEditingController(text: existing?.phone ?? '');
    final address = TextEditingController(text: existing?.address ?? '');
    final limit = TextEditingController(
      text: existing == null ? '' : '${existing.creditLimit}',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: _dialogInset(ctx),
        title: Text(existing == null ? s.addCustomer : s.edit),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: InputDecoration(labelText: s.name),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: s.phone),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: address,
                  decoration: InputDecoration(labelText: s.address),
                ),
                const SizedBox(height: 12),
                NumberField(controller: limit, label: s.creditLimit),
              ],
            ),
          ),
        ),
        actions: [
          if (existing != null && state.isOwner)
            TextButton(
              onPressed: () async {
                final yes = await confirmDialog(
                  ctx,
                  s: s,
                  title: s.deleteConfirm,
                  destructive: true,
                );
                if (!yes) return;
                await state.repo.deleteCustomer(
                  existing.id ?? 0,
                  actor: state.actor,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: Text(s.delete),
            ),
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
    );
    if (ok != true || !mounted) return;
    if (name.text.trim().isEmpty) {
      showSnack(context, '${s.name}: ${s.required}');
      return;
    }
    await state.repo.saveCustomer(
      Customer(
        id: existing?.id,
        name: name.text.trim(),
        phone: phone.text.trim(),
        address: address.text.trim(),
        creditLimit: parseMmk(limit.text) ?? 0,
        balance: existing?.balance ?? 0,
        points: existing?.points ?? 0,
        isSample: existing?.isSample ?? false,
      ),
    );
    state.bump();
  }

  Future<void> _entry(AppState state, Customer customer, bool repay) async {
    final s = state.s;
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: _dialogInset(ctx),
        title: Text(repay ? s.repay : s.takeCredit),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${customer.name} · ${s.balance}: ${formatMmk(customer.balance, state.settings.currencyLabel)}',
                ),
                const SizedBox(height: 12),
                NumberField(controller: amount, label: s.amount),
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
            child: Text(s.confirm),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final value = parseMmk(amount.text);
    if (value == null || value <= 0) {
      showSnack(context, s.invalidNumber);
      return;
    }
    await state.repo.addCreditEntry(
      customerId: customer.id ?? 0,
      amount: repay ? -value : value,
      note: note.text.trim(),
      actor: state.actor,
    );
    state.bump();
  }

  Future<void> _detail(AppState state, Customer customer) async {
    final s = state.s;
    final entries = await state.repo.creditEntries(customer.id ?? 0);
    final history = await state.repo.customerSales(customer.id ?? 0, limit: 20);
    if (!mounted) return;
    final balance = creditBalance(entries.map((e) => e.amount));
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: _dialogInset(ctx),
        title: Text(
          customer.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (customer.phone.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.phone_outlined),
                    title: Text(
                      customer.phone,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (customer.address.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.place_outlined),
                    title: Text(
                      customer.address,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                InfoRow(
                  label: s.balance,
                  bold: true,
                  value: _moneyCap(
                    MoneyText(balance, label: state.settings.currencyLabel),
                  ),
                ),
                if (customer.creditLimit > 0)
                  InfoRow(
                    label: s.creditLimit,
                    value: _moneyCap(
                      MoneyText(
                        customer.creditLimit,
                        label: state.settings.currencyLabel,
                      ),
                    ),
                  ),
                InfoRow(
                  label: s.loyaltyPoints,
                  value: _moneyCap(
                    Text('${formatQty(customer.points)} ${s.points}'),
                  ),
                ),
                const Divider(),
                Text(
                  s.purchaseHistory,
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                if (history.isEmpty) Text(s.noData),
                for (final sale in history)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.receipt_long_outlined),
                    title: Text(
                      '${s.receiptNo} ${sale.receiptNo}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      fmtDateTime(sale.createdAt),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: _moneyCap(
                      MoneyText(
                        sale.total,
                        label: state.settings.currencyLabel,
                      ),
                    ),
                  ),
                const Divider(),
                Text(s.ledger, style: Theme.of(ctx).textTheme.titleMedium),
                if (entries.isEmpty) Text(s.noData),
                for (final e in entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      e.note.isEmpty
                          ? (e.amount >= 0 ? s.takeCredit : s.repay)
                          : e.note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${fmtDateTime(e.createdAt)} · ${e.actor}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: _moneyCap(
                      MoneyText(e.amount, label: state.settings.currencyLabel),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.close)),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _entry(state, customer, false);
            },
            child: Text(s.takeCredit),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _entry(state, customer, true);
            },
            child: Text(s.repay),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_seenRevision != state.revision) {
      _seenRevision = state.revision;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => mounted ? _load(state) : null,
      );
    }
    final query = _search.text.trim().toLowerCase();
    final visible = _customers
        .where(
          (c) =>
              query.isEmpty ||
              c.name.toLowerCase().contains(query) ||
              c.phone.contains(query),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(s.customers, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.person_add_outlined),
        label: Text(
          s.addCustomer,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onPressed: () => _form(state, null),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    labelText: s.searchHint,
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? ErrorRetry(
                        s: s,
                        error: _error!,
                        onRetry: () => _load(state),
                      )
                    : visible.isEmpty
                    ? EmptyState(
                        icon: Icons.people_outline,
                        message: s.noData,
                        actionLabel: s.addCustomer,
                        onAction: () => _form(state, null),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _load(state),
                        child: ListView.builder(
                          itemCount: visible.length,
                          itemBuilder: (context, i) {
                            final c = visible[i];
                            final oldest = _oldestCredit[c.id];
                            final days = oldest == null
                                ? 0
                                : daysOverdue(oldest, DateTime.now());
                            final overdue = c.balance > 0 && days > 30;
                            return ListTile(
                              leading: const Icon(Icons.person_outline),
                              title: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      c.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (c.isSample) ...[
                                    const SizedBox(width: 8),
                                    SampleBadge(s.sample),
                                  ],
                                ],
                              ),
                              subtitle: Text(
                                [
                                  if (c.phone.isNotEmpty) c.phone,
                                  if (c.points > 0)
                                    '${s.loyaltyPoints}: ${formatQty(c.points)}',
                                  if (c.balance > 0 && oldest != null)
                                    '${s.overdue}: ${agingLabel(days, s.en)}',
                                ].join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: overdue
                                      ? Theme.of(context).colorScheme.error
                                      : null,
                                  fontWeight: overdue
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                              trailing: _moneyCap(
                                MoneyText(
                                  c.balance,
                                  label: state.settings.currencyLabel,
                                  style: TextStyle(
                                    color: overdue
                                        ? Theme.of(context).colorScheme.error
                                        : null,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              onTap: () => _detail(state, c),
                              onLongPress: () => _form(state, c),
                            );
                          },
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${s.customers}: ${formatQty(visible.length)}',
                      ),
                    ),
                    _moneyCap(
                      MoneyText(
                        visible.fold(
                          0,
                          (sum, e) => sum + (e.balance > 0 ? e.balance : 0),
                        ),
                        label: state.settings.currencyLabel,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
