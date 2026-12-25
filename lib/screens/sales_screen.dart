import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../services/receipt_service.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/print_action.dart';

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

enum _Range { today, week, month, custom, all }

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  final _search = TextEditingController();
  _Range _range = _Range.today;
  DateTimeRange? _custom;
  List<Sale> _sales = [];
  bool _loading = true;
  Object? _error;
  int _seenRevision = -1;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  (DateTime?, DateTime?) _bounds() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_range) {
      case _Range.today:
        return (today, today);
      case _Range.week:
        return (today.subtract(Duration(days: today.weekday - 1)), today);
      case _Range.month:
        return (DateTime(now.year, now.month, 1), today);
      case _Range.custom:
        return (_custom?.start, _custom?.end);
      case _Range.all:
        return (null, null);
    }
  }

  Future<void> _load(AppState state) async {
    setState(() => _loading = true);
    try {
      final (from, to) = _bounds();
      final sales = await state.repo.listSales(
        from: from,
        to: to,
        query: _search.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _sales = sales;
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

  Color _statusColor(BuildContext context, SaleStatus status) {
    switch (status) {
      case SaleStatus.completed:
        return Colors.green;
      case SaleStatus.refunded:
        return Colors.orange;
      case SaleStatus.voided:
        return Theme.of(context).colorScheme.error;
    }
  }

  Future<void> _detail(AppState state, Sale sale) async {
    final s = state.s;
    final detail = await state.repo.saleDetail(sale.id ?? 0);
    if (!mounted) return;
    final label = state.settings.currencyLabel;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: _dialogInset(ctx),
        title: Text(
          '${s.receipt} ${sale.receiptNo}',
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
                Text(fmtDateTime(sale.createdAt)),
                if (sale.customerName.isNotEmpty) Text(sale.customerName),
                Text('${s.actor}: ${sale.actor}'),
                Chip(
                  label: Text(
                    sale.status.label(s.en),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  side: BorderSide(color: _statusColor(ctx, sale.status)),
                ),
                const Divider(),
                if (detail == null)
                  Text(s.noData)
                else
                  for (final item in detail.items)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        item.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${formatQty(item.qty)} ${item.unitName} × ${formatMmk(item.unitPrice, label)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: _moneyCap(
                        MoneyText(item.lineTotal, label: label),
                      ),
                    ),
                const Divider(),
                InfoRow(
                  label: s.subtotal,
                  value: _moneyCap(MoneyText(sale.subtotal, label: label)),
                ),
                if (sale.discountAmount > 0)
                  InfoRow(
                    label: s.discount,
                    value: _moneyCap(
                      MoneyText(-sale.discountAmount, label: label),
                    ),
                  ),
                if (sale.serviceFeeAmount > 0)
                  InfoRow(
                    label: s.serviceFee,
                    value: _moneyCap(
                      MoneyText(sale.serviceFeeAmount, label: label),
                    ),
                  ),
                if (sale.taxAmount > 0)
                  InfoRow(
                    label: s.tax,
                    value: _moneyCap(MoneyText(sale.taxAmount, label: label)),
                  ),
                InfoRow(
                  label: s.total,
                  bold: true,
                  value: _moneyCap(MoneyText(sale.total, label: label)),
                ),
                InfoRow(
                  label: s.paid,
                  value: _moneyCap(MoneyText(sale.paidAmount, label: label)),
                ),
                InfoRow(
                  label: s.change,
                  value: _moneyCap(MoneyText(sale.changeAmount, label: label)),
                ),
                InfoRow(
                  label: s.paymentMethod,
                  value: _moneyCap(Text(sale.paymentMethod.label(s.en))),
                ),
                if (state.isOwner)
                  InfoRow(
                    label: s.profit,
                    value: _moneyCap(
                      MoneyText(sale.profitEstimate, label: label),
                    ),
                  ),
                if (sale.note.isNotEmpty) Text('${s.note}: ${sale.note}'),
                const Divider(),
                // Secondary actions live in the scrollable content as a
                // Wrap: as AlertDialog actions they would stack into a
                // tall column on narrow / landscape (360dp-high) screens.
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (detail != null) ...[
                      TextButton.icon(
                        icon: const Icon(Icons.print_outlined),
                        label: Text(
                          s.print,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: () => handleReceiptPrint(
                          ctx,
                          detail: detail,
                          settings: state.settings,
                          s: s,
                          onTransport: (kind) => state.updateSettings(
                            state.settings.copyWith(
                              btPrinterTransport: kind.name,
                            ),
                          ),
                          onTransportInvalidated: (_) => state.updateSettings(
                            state.settings.copyWith(btPrinterTransport: ''),
                          ),
                        ),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.share_outlined),
                        label: Text(
                          s.sharePdf,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: () => ReceiptService.shareReceiptPdf(
                          detail: detail,
                          settings: state.settings,
                          context: ctx,
                        ),
                      ),
                    ],
                    if (state.isOwner &&
                        sale.status == SaleStatus.completed) ...[
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _reverse(state, sale, refund: true);
                        },
                        child: Text(
                          s.refund,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _reverse(state, sale, refund: false);
                        },
                        child: Text(
                          s.voidSale,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.close),
          ),
        ],
      ),
    );
  }

  Future<void> _reverse(
    AppState state,
    Sale sale, {
    required bool refund,
  }) async {
    final s = state.s;
    final reason = await promptText(
      context,
      s: s,
      title: refund ? s.refund : s.voidSale,
      label: s.reason,
    );
    if (reason == null || !mounted) return;
    final ok = await confirmDialog(
      context,
      s: s,
      title: refund ? s.refund : s.voidSale,
      message:
          '${sale.receiptNo} · ${formatMmk(sale.total, state.settings.currencyLabel)}',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      if (refund) {
        await state.repo.refundSale(sale.id ?? 0, actor: state.actor);
      } else {
        await state.repo.voidSale(sale.id ?? 0, actor: state.actor);
      }
      if (reason.isNotEmpty) {
        await state.repo.addAudit(
          refund ? 'refund_reason' : 'void_reason',
          '${sale.receiptNo}: $reason',
          state.actor,
        );
      }
      state.bump();
    } catch (e) {
      if (mounted) showSnack(context, '${s.error}: $e');
    }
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
    final ranges = <(_Range, String)>[
      (_Range.today, s.today),
      (_Range.week, s.thisWeek),
      (_Range.month, s.thisMonth),
      (_Range.custom, s.customRange),
      (_Range.all, s.all),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(s.sales, maxLines: 1, overflow: TextOverflow.ellipsis),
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
                    labelText: '${s.search} · ${s.receiptNo}',
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onSubmitted: (_) => _load(state),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Row(
                  children: [
                    for (final (range, label) in ranges)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected: _range == range,
                          onSelected: (_) async {
                            if (range == _Range.custom) {
                              final now = DateTime.now();
                              final picked = await showDateRangePicker(
                                context: context,
                                firstDate: DateTime(now.year - 5),
                                lastDate: DateTime(now.year + 1),
                                initialDateRange:
                                    _custom ??
                                    DateTimeRange(
                                      start: DateTime(now.year, now.month, 1),
                                      end: now,
                                    ),
                              );
                              if (picked == null || !mounted) return;
                              setState(() {
                                _range = range;
                                _custom = picked;
                              });
                            } else {
                              setState(() => _range = range);
                            }
                            _load(state);
                          },
                        ),
                      ),
                  ],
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
                    : _sales.isEmpty
                    ? EmptyState(
                        icon: Icons.receipt_long_outlined,
                        message: s.noData,
                      )
                    : RefreshIndicator(
                        onRefresh: () => _load(state),
                        child: ListView.builder(
                          itemCount: _sales.length,
                          itemBuilder: (context, i) {
                            final sale = _sales[i];
                            return ListTile(
                              leading: const Icon(Icons.receipt_long_outlined),
                              title: Text(
                                sale.receiptNo,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${fmtDateTime(sale.createdAt)} · ${sale.paymentMethod.label(s.en)}'
                                '${sale.customerName.isEmpty ? '' : ' · ${sale.customerName}'}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _moneyCap(
                                    MoneyText(
                                      sale.total,
                                      label: state.settings.currencyLabel,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 140,
                                    ),
                                    child: Text(
                                      sale.status.label(s.en),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.end,
                                      style: TextStyle(
                                        color: _statusColor(
                                          context,
                                          sale.status,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () => _detail(state, sale),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
