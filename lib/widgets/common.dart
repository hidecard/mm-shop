import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/money.dart';
import '../l10n/strings.dart';

/// Money in integer MMK, formatted through [formatMmk].
class MoneyText extends StatelessWidget {
  final int amount;
  final String? label;
  final TextStyle? style;
  const MoneyText(this.amount, {super.key, this.label, this.style});

  @override
  Widget build(BuildContext context) {
    final text = label == null ? formatMmk(amount) : formatMmk(amount, label!);
    return Text(text, style: style);
  }
}

class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final IconData? icon;
  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 22),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(title,
                      style: Theme.of(context).textTheme.titleMedium),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyState({
    super.key,
    this.icon = Icons.inbox_outlined,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorRetry extends StatelessWidget {
  final Strings s;
  final Object error;
  final VoidCallback onRetry;
  const ErrorRetry(
      {super.key, required this.s, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.error_outline,
      message: '${s.error}\n$error',
      actionLabel: s.retry,
      onAction: onRetry,
    );
  }
}

Future<bool> confirmDialog(
  BuildContext context, {
  required Strings s,
  required String title,
  String? message,
  String? confirmLabel,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel ?? s.confirm),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Text / number prompt. Returns null when cancelled.
Future<String?> promptText(
  BuildContext context, {
  required Strings s,
  required String title,
  String initial = '',
  String? label,
  bool numeric = false,
  bool signed = false,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: numeric
            ? TextInputType.numberWithOptions(signed: signed, decimal: true)
            : TextInputType.text,
        inputFormatters: numeric
            ? [
                FilteringTextInputFormatter.allow(
                    RegExp(signed ? r'^-?\d*\.?\d*$' : r'^\d*\.?\d*$'))
              ]
            : null,
        decoration: InputDecoration(labelText: label ?? title),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(s.confirm)),
      ],
    ),
  );
}

class NumberField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? suffix;
  final bool signed;
  final bool decimal;
  final ValueChanged<String>? onChanged;
  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    this.suffix,
    this.signed = false,
    this.decimal = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType:
          TextInputType.numberWithOptions(signed: signed, decimal: decimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(
            signed ? r'^-?\d*\.?\d*$' : r'^\d*\.?\d*$'))
      ],
      decoration: InputDecoration(labelText: label, suffixText: suffix),
      onChanged: onChanged,
    );
  }
}

class QtyStepper extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  const QtyStepper(
      {super.key, required this.value, required this.onChanged, this.min = 1});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.remove_circle_outline),
          iconSize: 28,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: value > min ? () => onChanged(value - 1) : null,
        ),
        InkWell(
          onTap: () async {
            final text = await promptText(
              context,
              s: const Strings(false),
              title: 'Qty',
              initial: '$value',
              numeric: true,
            );
            final parsed = text == null ? null : int.tryParse(text);
            if (parsed != null && parsed >= min) onChanged(parsed);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Text(formatQty(value),
                style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.add_circle_outline),
          iconSize: 28,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: () => onChanged(value + 1),
        ),
      ],
    );
  }
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));
}

String fmtDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String fmtDateTime(DateTime d) =>
    '${fmtDate(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Small "sample data" pill (a full Chip is too tall inside rows).
class SampleBadge extends StatelessWidget {
  final String label;
  const SampleBadge(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 11, color: scheme.onSecondaryContainer)),
    );
  }
}

/// Label/value row used in summaries and detail dialogs.
class InfoRow extends StatelessWidget {
  final String label;
  final Widget value;
  final bool bold;
  const InfoRow(
      {super.key, required this.label, required this.value, this.bold = false});

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(fontWeight: FontWeight.bold)
        : Theme.of(context).textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          DefaultTextStyle(style: style ?? const TextStyle(), child: value),
        ],
      ),
    );
  }
}
