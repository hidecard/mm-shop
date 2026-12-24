import 'dart:convert';

import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// Tables screen (v1.3.0, table mode). A table is occupied when a held
/// cart named `Table N` (or `စားပွဲ N`) exists — the POS holds table
/// orders under that name. Tapping a table calls [onPick] when given,
/// otherwise pops the route with the table number (int).

/// (line count, total qty, total amount) decoded from held-cart JSON.
(int, int, int) _heldTotals(String linesJson) {
  try {
    final decoded = jsonDecode(linesJson);
    if (decoded is! List) return (0, 0, 0);
    var qty = 0;
    var amount = 0;
    for (final line in decoded) {
      if (line is Map) {
        final q = (line['qty'] as num?)?.toInt() ?? 0;
        final price = (line['unitPrice'] as num?)?.toInt() ?? 0;
        qty += q;
        amount += q * price;
      }
    }
    return (decoded.length, qty, amount);
  } catch (_) {
    return (0, 0, 0);
  }
}

class TablesScreen extends StatefulWidget {
  /// Called with the picked table number. When null, the route pops
  /// with the table number as its result instead.
  final ValueChanged<int>? onPick;
  const TablesScreen({super.key, this.onPick});

  @override
  State<TablesScreen> createState() => _TablesScreenState();
}

class _TablesScreenState extends State<TablesScreen> {
  Future<List<HeldCart>>? _future;
  int _seenRevision = -1;

  void _pick(int tableNo) {
    final onPick = widget.onPick;
    if (onPick != null) {
      onPick(tableNo);
    } else {
      Navigator.pop(context, tableNo);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = state.repo.listHeldCarts();
    }
    final scheme = Theme.of(context).colorScheme;
    final label = state.settings.currencyLabel;
    final tableCount =
        state.settings.tableCount < 1 ? 1 : state.settings.tableCount;
    return Scaffold(
      appBar: AppBar(title: Text(s.tables)),
      body: FutureBuilder<List<HeldCart>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetry(
              s: s,
              error: snap.error!,
              onRetry: () =>
                  setState(() => _future = state.repo.listHeldCarts()),
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final byName = <String, HeldCart>{
            for (final cart in snap.data!) cart.name.trim(): cart,
          };
          HeldCart? cartFor(int n) =>
              byName['Table $n'] ?? byName['စားပွဲ $n'];
          final occupiedCount = [
            for (var n = 1; n <= tableCount; n++)
              if (cartFor(n) != null) n,
          ].length;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Wrap(spacing: 8, runSpacing: 6, children: [
                  Chip(
                    avatar: Icon(Icons.table_restaurant_outlined,
                        size: 18, color: scheme.error),
                    label: Text(
                        '${s.occupied}: ${formatQty(occupiedCount)}'),
                  ),
                  Chip(
                    avatar: Icon(Icons.table_restaurant_outlined,
                        size: 18, color: scheme.primary),
                    label: Text(
                        '${s.free}: ${formatQty(tableCount - occupiedCount)}'),
                  ),
                  Chip(
                    avatar: const Icon(Icons.touch_app_outlined, size: 18),
                    label: Text(s.openTable),
                  ),
                ]),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Tile width stays >= ~140dp so labels fit at 320dp
                    // and in landscape; tiles grow with 1.3x text.
                    final columns =
                        (constraints.maxWidth / 150).floor().clamp(2, 6).toInt();
                    final scale = context.clampedTextScale;
                    return GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate:
                          SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 1.05 / scale,
                      ),
                      itemCount: tableCount,
                      itemBuilder: (context, i) {
                        final n = i + 1;
                        final cart = cartFor(n);
                        final occupied = cart != null;
                        final (lines, qty, amount) = occupied
                            ? _heldTotals(cart.linesJson)
                            : (0, 0, 0);
                        final accent =
                            occupied ? scheme.error : scheme.primary;
                        return Card(
                          color: occupied
                              ? scheme.errorContainer
                              : scheme.primaryContainer,
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _pick(n),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.table_restaurant_outlined,
                                      size: 34, color: accent),
                                  const SizedBox(height: 6),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '${s.table} $n',
                                      maxLines: 1,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 9, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.16),
                                      borderRadius:
                                          BorderRadius.circular(24),
                                    ),
                                    child: Text(
                                      occupied ? s.occupied : s.free,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 12, color: accent),
                                    ),
                                  ),
                                  if (occupied) ...[
                                    const SizedBox(height: 6),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        '${s.itemCount}: ${formatQty(lines)}'
                                        ' · ${s.qty}: ${formatQty(qty)}',
                                        maxLines: 1,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: MoneyText(amount,
                                          label: label,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                  fontWeight:
                                                      FontWeight.bold)),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
