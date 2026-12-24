import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// Catalog list screens (v1.3.0): categories, units, expiry dates and
/// the purchase-price list. Each screen owns its Scaffold so the More
/// grid can push it directly. Design: theme-seeded teal cards with a
/// left accent bar and pill counters (own design, icons only).

String _t(Strings s, String my, String en) => s.en ? en : my;

bool _matches(String query, Iterable<String> fields) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return fields.any((f) => f.toLowerCase().contains(q));
}

class _SearchField extends StatelessWidget {
  final Strings s;
  final ValueChanged<String> onChanged;
  const _SearchField({required this.s, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: s.searchHint,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}

/// Card row with a coloured left accent bar; content wraps instead of
/// overflowing at 320dp / 1.3x text.
class _AccentCard extends StatelessWidget {
  final Color accent;
  final Widget child;
  final VoidCallback? onTap;
  const _AccentCard({required this.accent, required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;
  const _Pill({required this.icon, required this.text, this.color});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = color ?? scheme.onSecondaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: (color ?? scheme.secondaryContainer).withValues(
          alpha: color == null ? 1 : 0.14,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 230),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// Persistent footer bar (grand totals). Wraps on narrow screens.
class _FooterBar extends StatelessWidget {
  final List<Widget> children;
  const _FooterBar({required this.children});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Wrap(
            spacing: 18,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: children,
          ),
        ),
      ),
    );
  }
}

Widget _footerPair(BuildContext context, String label, Widget value) {
  final style = Theme.of(context).textTheme.titleMedium;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 190),
        child: Text(
          label,
          style: style,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      const SizedBox(width: 8),
      moneyCap(
        DefaultTextStyle(
          style:
              style?.copyWith(fontWeight: FontWeight.bold) ??
              const TextStyle(fontWeight: FontWeight.bold),
          child: value,
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Categories
// ---------------------------------------------------------------------------

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  Future<List<CategorySummary>>? _future;
  int _seenRevision = -1;
  String _query = '';

  void _reload(AppState state) =>
      setState(() => _future = state.repo.categorySummaries());

  Future<void> _addOrEdit(AppState state, [Category? existing]) async {
    final s = state.s;
    final name = await promptText(
      context,
      s: s,
      title: existing == null ? s.addCategory : s.categories,
      initial: existing?.name ?? '',
      label: s.name,
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    await state.repo.saveCategory(
      Category(
        id: existing?.id,
        name: name.trim(),
        sortOrder: existing?.sortOrder ?? 0,
      ),
    );
    state.bump();
    if (mounted) showSnack(context, s.saved);
  }

  Future<void> _delete(AppState state, Category category) async {
    final s = state.s;
    final ok = await confirmDialog(
      context,
      s: s,
      title: s.deleteConfirm,
      message: category.name,
      confirmLabel: s.delete,
      destructive: true,
    );
    if (!ok || category.id == null) return;
    await state.repo.deleteCategory(category.id!);
    state.bump();
    if (mounted) showSnack(context, s.deleted);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = state.repo.categorySummaries();
    }
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.categories)),
      floatingActionButton: state.isOwner
          ? FloatingActionButton.extended(
              onPressed: () => _addOrEdit(state),
              icon: const Icon(Icons.add),
              label: Text(s.add),
            )
          : null,
      body: Column(
        children: [
          _SearchField(s: s, onChanged: (v) => setState(() => _query = v)),
          Expanded(
            child: FutureBuilder<List<CategorySummary>>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorRetry(
                    s: s,
                    error: snap.error!,
                    onRetry: () => _reload(state),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final all = snap.data!;
                final rows = all
                    .where((r) => _matches(_query, [r.category.name]))
                    .toList();
                if (rows.isEmpty) {
                  return EmptyState(
                    icon: Icons.category_outlined,
                    message: s.noData,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 88),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final row = rows[i];
                    return _AccentCard(
                      accent: scheme.primary,
                      onTap: state.isOwner
                          ? () => _addOrEdit(state, row.category)
                          : null,
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: scheme.primaryContainer,
                            child: Icon(
                              Icons.category_outlined,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row.category.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 5),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    _Pill(
                                      icon: Icons.inventory_2_outlined,
                                      text:
                                          '${s.productCount}: ${formatQty(row.productCount)}',
                                    ),
                                    if (state.isOwner)
                                      _Pill(
                                        icon: Icons.payments_outlined,
                                        text:
                                            '${s.stockValue}: ${formatMmk(row.stockValue, state.settings.currencyLabel)}',
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (state.isOwner)
                            PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert),
                              onSelected: (v) => v == 'edit'
                                  ? _addOrEdit(state, row.category)
                                  : _delete(state, row.category),
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text(s.edit),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text(s.delete),
                                ),
                              ],
                            ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: FutureBuilder<List<CategorySummary>>(
        future: _future,
        builder: (context, snap) {
          final all = snap.data ?? const <CategorySummary>[];
          final products = all.fold<int>(0, (sum, r) => sum + r.productCount);
          final value = all.fold<int>(0, (sum, r) => sum + r.stockValue);
          return _FooterBar(
            children: [
              _footerPair(context, s.productCount, Text(formatQty(products))),
              if (state.isOwner)
                _footerPair(
                  context,
                  s.grandTotal,
                  MoneyText(value, label: state.settings.currencyLabel),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Units
// ---------------------------------------------------------------------------

class UnitsScreen extends StatefulWidget {
  const UnitsScreen({super.key});

  @override
  State<UnitsScreen> createState() => _UnitsScreenState();
}

class _UnitsScreenState extends State<UnitsScreen> {
  Future<List<UnitSummary>>? _future;
  int _seenRevision = -1;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = state.repo.unitSummaries();
    }
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.unitsList)),
      body: Column(
        children: [
          _SearchField(s: s, onChanged: (v) => setState(() => _query = v)),
          Expanded(
            child: FutureBuilder<List<UnitSummary>>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorRetry(
                    s: s,
                    error: snap.error!,
                    onRetry: () =>
                        setState(() => _future = state.repo.unitSummaries()),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows = snap.data!
                    .where((r) => _matches(_query, [r.name]))
                    .toList();
                if (rows.isEmpty) {
                  return EmptyState(
                    icon: Icons.straighten_outlined,
                    message: s.noData,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 16),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final row = rows[i];
                    return _AccentCard(
                      accent: scheme.tertiary,
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: scheme.tertiaryContainer,
                            child: Icon(
                              Icons.straighten_outlined,
                              color: scheme.onTertiaryContainer,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                if (row.conversionNote.trim().isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    '${s.unitConversion}: ${row.conversionNote}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _Pill(
                            icon: Icons.inventory_2_outlined,
                            text: '${s.itemCount}: ${formatQty(row.itemCount)}',
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: FutureBuilder<List<UnitSummary>>(
        future: _future,
        builder: (context, snap) {
          final all = snap.data ?? const <UnitSummary>[];
          final items = all.fold<int>(0, (sum, r) => sum + r.itemCount);
          return _FooterBar(
            children: [
              _footerPair(context, s.totalUnits, Text(formatQty(all.length))),
              _footerPair(context, s.itemCount, Text(formatQty(items))),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Expiry list
// ---------------------------------------------------------------------------

class ExpiryScreen extends StatefulWidget {
  const ExpiryScreen({super.key});

  @override
  State<ExpiryScreen> createState() => _ExpiryScreenState();
}

class _ExpiryScreenState extends State<ExpiryScreen> {
  Future<List<Product>>? _future;
  int _seenRevision = -1;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = state.repo.expiryList();
    }
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return Scaffold(
      appBar: AppBar(title: Text(s.expiryList)),
      body: Column(
        children: [
          _SearchField(s: s, onChanged: (v) => setState(() => _query = v)),
          Expanded(
            child: FutureBuilder<List<Product>>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorRetry(
                    s: s,
                    error: snap.error!,
                    onRetry: () =>
                        setState(() => _future = state.repo.expiryList()),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows = snap.data!
                    .where(
                      (p) => _matches(_query, [p.name, p.nameEn, p.barcode]),
                    )
                    .toList();
                if (rows.isEmpty) {
                  return EmptyState(
                    icon: Icons.event_busy_outlined,
                    message: s.noData,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 16),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final p = rows[i];
                    final expiry = p.expiryDate == null
                        ? null
                        : DateTime.tryParse(p.expiryDate!);
                    final daysLeft = expiry == null
                        ? null
                        : DateTime(
                            expiry.year,
                            expiry.month,
                            expiry.day,
                          ).difference(today).inDays;
                    final Color accent;
                    final String badge;
                    if (daysLeft == null) {
                      accent = scheme.outline;
                      badge = s.noExpiryDate;
                    } else if (daysLeft < 0) {
                      accent = scheme.error;
                      badge =
                          '${s.overdue} ${formatQty(-daysLeft)} ${_t(s, 'ရက်', 'days')}';
                    } else if (daysLeft == 0) {
                      accent = scheme.error;
                      badge = _t(s, 'ယနေ့ ကုန်မည်', 'Expires today');
                    } else if (daysLeft <= 30) {
                      accent = const Color(0xFFEF6C00);
                      badge =
                          '${formatQty(daysLeft)} ${_t(s, 'ရက် ကျန်', 'days left')}';
                    } else {
                      accent = scheme.primary;
                      badge =
                          '${formatQty(daysLeft)} ${_t(s, 'ရက် ကျန်', 'days left')}';
                    }
                    return _AccentCard(
                      accent: accent,
                      child: Row(
                        children: [
                          Icon(Icons.event_outlined, color: accent),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        p.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                    ),
                                    if (p.isSample) ...[
                                      const SizedBox(width: 6),
                                      SampleBadge(s.sample),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  expiry == null
                                      ? s.noExpiryDate
                                      : '${s.expiryDate}: ${fmtDate(expiry)}',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 5),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    _Pill(
                                      icon: Icons.schedule_outlined,
                                      text: badge,
                                      color: accent,
                                    ),
                                    _Pill(
                                      icon: Icons.inventory_2_outlined,
                                      text:
                                          '${s.stockQty}: ${formatQty(p.stockBaseQty)} ${p.baseUnit}',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Purchase price list (cost + stock value are owner-only)
// ---------------------------------------------------------------------------

class PurchasePriceScreen extends StatefulWidget {
  const PurchasePriceScreen({super.key});

  @override
  State<PurchasePriceScreen> createState() => _PurchasePriceScreenState();
}

class _PurchasePriceScreenState extends State<PurchasePriceScreen> {
  Future<List<Product>>? _future;
  int _seenRevision = -1;
  String _query = '';
  bool _az = true;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = state.repo.expiryList();
    }
    if (!state.isOwner) {
      return OwnerOnlyPage(title: s.purchasePriceList, s: s);
    }
    final scheme = Theme.of(context).colorScheme;
    final label = state.settings.currencyLabel;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.purchasePriceList),
        actions: [
          IconButton(
            tooltip: _az ? 'A-Z' : 'Z-A',
            icon: Icon(
              _az ? Icons.sort_by_alpha : Icons.sort_by_alpha_outlined,
            ),
            onPressed: () => setState(() => _az = !_az),
          ),
        ],
      ),
      body: Column(
        children: [
          _SearchField(s: s, onChanged: (v) => setState(() => _query = v)),
          Expanded(
            child: FutureBuilder<List<Product>>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorRetry(
                    s: s,
                    error: snap.error!,
                    onRetry: () =>
                        setState(() => _future = state.repo.expiryList()),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows =
                    snap.data!
                        .where(
                          (p) =>
                              _matches(_query, [p.name, p.nameEn, p.barcode]),
                        )
                        .toList()
                      ..sort((a, b) {
                        final cmp = a.name.toLowerCase().compareTo(
                          b.name.toLowerCase(),
                        );
                        return _az ? cmp : -cmp;
                      });
                if (rows.isEmpty) {
                  return EmptyState(
                    icon: Icons.price_change_outlined,
                    message: s.noData,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 16),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final p = rows[i];
                    final value = p.costPrice * p.stockBaseQty;
                    return _AccentCard(
                      accent: scheme.secondary,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  p.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                              if (p.isSample) SampleBadge(s.sample),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (state.isOwner)
                                _Pill(
                                  icon: Icons.shopping_cart_outlined,
                                  text:
                                      '${s.costPrice}: ${formatMmk(p.costPrice, label)}',
                                ),
                              _Pill(
                                icon: Icons.sell_outlined,
                                text:
                                    '${s.retailPrice}: ${formatMmk(p.retailPrice, label)}',
                              ),
                              _Pill(
                                icon: Icons.storefront_outlined,
                                text:
                                    '${s.wholesalePrice}: ${formatMmk(p.wholesalePrice, label)}',
                              ),
                              _Pill(
                                icon: Icons.inventory_2_outlined,
                                text:
                                    '${s.stockQty}: ${formatQty(p.stockBaseQty)} ${p.baseUnit}',
                              ),
                              if (state.isOwner)
                                _Pill(
                                  icon: Icons.payments_outlined,
                                  text:
                                      '${s.stockValue}: ${formatMmk(value, label)}',
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: FutureBuilder<List<Product>>(
        future: _future,
        builder: (context, snap) {
          final all = (snap.data ?? const <Product>[])
              .where((p) => _matches(_query, [p.name, p.nameEn, p.barcode]))
              .toList();
          final value = all.fold<int>(
            0,
            (sum, p) => sum + p.costPrice * p.stockBaseQty,
          );
          return _FooterBar(
            children: [
              _footerPair(context, s.productCount, Text(formatQty(all.length))),
              if (state.isOwner)
                _footerPair(
                  context,
                  s.stockValueList,
                  MoneyText(value, label: label),
                ),
            ],
          );
        },
      ),
    );
  }
}
