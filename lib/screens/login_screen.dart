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

  Widget _key(String label, VoidCallback? onTap,
      {IconData? icon, required double height}) {
    // Expanded so the three keys always share the available width
    // (fixed 72dp keys + padding crowd a 320dp screen at large text).
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: FilledButton.tonal(
          style: FilledButton.styleFrom(
            minimumSize: Size(0, height),
            textStyle: const TextStyle(fontSize: 24),
          ),
          onPressed: onTap,
          child: icon != null
              ? Icon(icon, size: 28)
              : Text(label, maxLines: 1),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    // Landscape phones are ~360dp tall: shrink the header and keys so
    // the whole pad is visible without scrolling where possible.
    final size = MediaQuery.sizeOf(context);
    final shortScreen = size.height < 560;
    // Short AND wide (landscape phone): header left, pad right, so the
    // whole pad fits ~360dp of height without scrolling.
    final twoColumn = shortScreen && size.width >= 600;
    final keyHeight = shortScreen ? 52.0 : 64.0;
    final offset = Tween<double>(begin: 0, end: 12)
        .chain(CurveTween(curve: Curves.elasticIn))
        .animate(_shake);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(shortScreen ? 16 : 24),
            child: ConstrainedBox(
              constraints:
                  BoxConstraints(maxWidth: twoColumn ? 760 : 420),
              child: Builder(
                builder: (context) {
                  final header = <Widget>[
                  Icon(Icons.storefront,
                      size: shortScreen ? 36 : 72,
                      color: Theme.of(context).colorScheme.primary),
                  SizedBox(height: shortScreen ? 6 : 12),
                  Text(state.settings.shopName,
                      style: Theme.of(context).textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(s.appName,
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  SizedBox(height: shortScreen ? 12 : 24),
                  Text(s.enterPin,
                      style: Theme.of(context).textTheme.titleLarge,
                      textAlign: TextAlign.center),
                  SizedBox(height: shortScreen ? 8 : 16),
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
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ],
                  ];
                  final pad = <Widget>[
                    if (!twoColumn)
                      SizedBox(height: shortScreen ? 10 : 20),
                  for (final row in [
                    ['1', '2', '3'],
                    ['4', '5', '6'],
                    ['7', '8', '9'],
                  ])
                    Row(
                      children: row
                          .map((d) =>
                              _key(d, () => _press(d), height: keyHeight))
                          .toList(),
                    ),
                  Row(
                    children: [
                      _key('', _pin.isEmpty
                          ? null
                          : () => setState(() => _pin = ''),
                          icon: Icons.clear, height: keyHeight),
                      _key('0', () => _press('0'), height: keyHeight),
                      _key(
                          '',
                          _pin.isEmpty
                              ? null
                              : () => setState(() =>
                                  _pin = _pin.substring(0, _pin.length - 1)),
                          icon: Icons.backspace_outlined,
                          height: keyHeight),
                    ],
                  ),
                  if (_hasSample) ...[
                    SizedBox(height: shortScreen ? 10 : 20),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .secondaryContainer,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.info_outline, size: 18),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(s.samplePinHint,
                                textAlign: TextAlign.center),
                          ),
                        ],
                      ),
                    ),
                  ],
                  ];
                  if (twoColumn) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: header),
                        ),
                        const SizedBox(width: 24),
                        SizedBox(
                          width: 320,
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: pad),
                        ),
                      ],
                    );
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [...header, ...pad],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
