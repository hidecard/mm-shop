import 'package:flutter/material.dart';

import '../state/app_state.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  String _pin = '';
  String? _error;
  bool _checking = false;
  bool _hasSample = false;
  late final AnimationController _shake;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final state = AppScope.of(context);
      final has = await state.repo.hasSampleData();
      if (mounted) setState(() => _hasSample = has);
    });
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_pin.isEmpty || _checking) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    final state = AppScope.of(context);
    final staff = await state.repo.staffByPin(_pin);
    if (!mounted) return;
    setState(() => _checking = false);
    if (staff == null) {
      setState(() {
        _error = state.s.wrongPin;
        _pin = '';
      });
      _shake.forward(from: 0);
    } else {
      state.signIn(staff);
    }
  }

  void _press(String digit) {
    if (_pin.length >= 8) return;
    setState(() {
      _pin += digit;
      _error = null;
    });
    if (_pin.length >= 4) _submit();
  }

  Widget _key(String label, VoidCallback? onTap, {IconData? icon}) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: FilledButton.tonal(
        style: FilledButton.styleFrom(
          minimumSize: const Size(72, 64),
          textStyle: const TextStyle(fontSize: 24),
        ),
        onPressed: onTap,
        child: icon != null ? Icon(icon, size: 28) : Text(label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final offset = Tween<double>(begin: 0, end: 12)
        .chain(CurveTween(curve: Curves.elasticIn))
        .animate(_shake);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.storefront,
                      size: 72, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(state.settings.shopName,
                      style: Theme.of(context).textTheme.headlineMedium,
                      textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text(s.appName,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 24),
                  Text(s.enterPin,
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  AnimatedBuilder(
                    animation: offset,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(
                          _shake.isAnimating
                              ? (offset.value - 6).abs() - 6
                              : 0,
                          0),
                      child: child,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        4,
                        (i) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(
                            i < _pin.length
                                ? Icons.circle
                                : Icons.circle_outlined,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_checking) ...[
                    const SizedBox(height: 12),
                    const CircularProgressIndicator(),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ],
                  const SizedBox(height: 20),
                  for (final row in [
                    ['1', '2', '3'],
                    ['4', '5', '6'],
                    ['7', '8', '9'],
                  ])
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: row.map((d) => _key(d, () => _press(d))).toList(),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _key('', _pin.isEmpty
                          ? null
                          : () => setState(() => _pin = ''),
                          icon: Icons.clear),
                      _key('0', () => _press('0')),
                      _key(
                          '',
                          _pin.isEmpty
                              ? null
                              : () => setState(() =>
                                  _pin = _pin.substring(0, _pin.length - 1)),
                          icon: Icons.backspace_outlined),
                    ],
                  ),
                  if (_hasSample) ...[
                    const SizedBox(height: 20),
                    Chip(
                      avatar: const Icon(Icons.info_outline, size: 18),
                      label: Text(s.samplePinHint),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
