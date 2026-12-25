import 'package:flutter/material.dart';

import '../core/billing.dart';
import '../main.dart';
import 'shift/pin_counter.dart';
import 'theme.dart';
import 'widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _api, _org, _branch;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _busy = false;

  /// After a failed submit, fields re-check as you type so old errors clear.
  bool _tried = false;
  bool _showServer = false;
  bool _hide = true;
  String? _error;

  /// This device's PIN counter set-up, if any; [_useEmail] shows the email form instead.
  Json? _counter;
  bool _useEmail = false;

  @override
  void initState() {
    super.initState();
    PinCounter.load().then((value) {
      if (mounted && value != null) setState(() => _counter = value);
    }).catchError((_) {});
    final c = context.appRead.connection;
    _api = TextEditingController(text: '${c['api'] ?? ''}');
    _org = TextEditingController(text: '${c['organizationId'] ?? ''}');
    _branch = TextEditingController(text: '${c['branchId'] ?? ''}');
    _showServer = '${c['organizationId'] ?? ''}'.isEmpty;
  }

  @override
  void dispose() {
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) {
      setState(() {
        _tried = true;
        // Open the shop connection only when one of its fields is the problem.
        if (_org.text.trim().isEmpty || _branch.text.trim().isEmpty || Uri.tryParse(_api.text.trim())?.hasScheme != true) {
          _showServer = true;
        }
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.appRead.login(
        api: _api.text,
        organizationId: _org.text,
        branchId: _branch.text,
        email: _email.text,
        password: _password.text,
      );
    } catch (error) {
      if (mounted) setState(() => _error = errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 820;
    final pin = _counter != null && !_useEmail;
    final card = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: DecoratedBox(
        decoration: const BoxDecoration(),
        child: Padding(
          padding: EdgeInsets.zero,
          child: pin
              ? PinSignIn(counter: _counter!, onUseEmail: () => setState(() => _useEmail = true))
              : Form(
            key: _form,
            autovalidateMode: _tried ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
            child: AutofillGroup(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Sign in', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
                const SizedBox(height: 6),
                Text(context.app.sessionProblem ?? 'Welcome back. Open your shop register.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 28),
                TextFormField(
                  controller: _email,
                  autofocus: true,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  // Enter moves on to the password, on a keyboard or a phone.
                  onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                  decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline)),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your email' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _password,
                  focusNode: _passwordFocus,
                  obscureText: _hide,
                  textInputAction: TextInputAction.go,
                  autofillHints: const [AutofillHints.password],
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _hide ? 'Show password' : 'Hide password',
                      icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _hide = !_hide),
                    ),
                  ),
                  validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _showServer = !_showServer),
                    icon: Icon(_showServer ? Icons.expand_less : Icons.storefront_outlined, size: 18),
                    label: Text(_showServer
                        ? 'Hide shop connection'
                        : 'Shop: ${_org.text.isEmpty ? 'not set' : '${_org.text} · ${_branch.text}'}'),
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  child: _showServer
                      ? Column(children: [
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _api,
                            keyboardType: TextInputType.url,
                            decoration: const InputDecoration(labelText: 'Server address'),
                            onFieldSubmitted: (_) => _submit(),
                            validator: (v) => Uri.tryParse((v ?? '').trim())?.hasScheme == true ? null : 'Enter the server address',
                          ),
                          const SizedBox(height: 14),
                          LayoutBuilder(builder: (context, constraints) {
                            final org = TextFormField(
                              controller: _org,
                              decoration: const InputDecoration(labelText: 'Organization code'),
                              onFieldSubmitted: (_) => _submit(),
                              validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null,
                            );
                            final branch = TextFormField(
                              controller: _branch,
                              decoration: const InputDecoration(labelText: 'Branch code'),
                              onFieldSubmitted: (_) => _submit(),
                              validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null,
                            );
                            // Small phones stack the two codes so neither label is cut off.
                            if (constraints.maxWidth < 360) {
                              return Column(children: [org, const SizedBox(height: 14), branch]);
                            }
                            return Row(children: [Expanded(child: org), const SizedBox(width: 12), Expanded(child: branch)]);
                          }),
                        ])
                      : const SizedBox.shrink(),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600)),
                  ),
                const SizedBox(height: 18),
                if (_counter != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _useEmail = false),
                      icon: const Icon(Icons.dialpad, size: 18),
                      label: const Text('Sign in with PIN instead'),
                    ),
                  ),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), textStyle: const TextStyle(fontFamily: appFont, fontSize: 16, fontWeight: FontWeight.w700)),
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary))
                      : const Text('Sign in'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
    final scheme = Theme.of(context).colorScheme;
    Widget feature(IconData icon, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: Brand.sky.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(Tokens.rMd)),
              child: Icon(icon, size: 20, color: Brand.sky),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(body, style: const TextStyle(color: Brand.sidebarText, fontSize: 13.5, height: 1.4)),
              ]),
            ),
          ]),
        );
    // Short windows (a laptop browser can be under 700 px tall) get a smaller
    // logo and drop the feature list, so the panel never runs off the bottom.
    final height = MediaQuery.sizeOf(context).height;
    final short = height < 720;
    final tiny = height < 560;
    final brandPanel = Container(
      color: Brand.sidebar,
      padding: EdgeInsets.fromLTRB(56, short ? 32 : 48, 56, short ? 24 : 40),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        BrandLogo(height: short ? 96 : 132, onDark: true),
        const Spacer(),
        if (!tiny) ...[
          Container(width: 56, height: 4, decoration: BoxDecoration(color: Brand.red, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 22),
          const Text('The counter that\nkeeps up with you.',
              style: TextStyle(color: Colors.white, fontSize: 44, height: 1.08, fontWeight: FontWeight.w800, letterSpacing: -1.8)),
          const SizedBox(height: 16),
          const Text('Parts counter, stock and billing for motor parts shops.',
              style: TextStyle(color: Brand.sidebarText, fontSize: 17, height: 1.4)),
        ],
        if (!short) ...[
          const SizedBox(height: 40),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(children: [
              feature(Icons.qr_code_scanner, 'Scan, bill, print', 'Find any part by name, number or barcode and charge in seconds.'),
              feature(Icons.inventory_2_outlined, 'Stock that stays true', 'Every sale, return and purchase updates the shelf count.'),
              feature(Icons.cloud_done_outlined, 'Works offline', 'Keep selling when the internet drops. Sales sync when it is back.'),
            ]),
          ),
        ],
        const Spacer(),
        const Text('Cartunez POS · Get your car rolling in style.', style: TextStyle(color: Brand.sidebarText, fontSize: 12.5)),
      ]),
    );
    if (wide) {
      return Scaffold(
        backgroundColor: scheme.surface,
        body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(flex: 11, child: brandPanel),
          Expanded(
            flex: 10,
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32), child: card),
              ),
            ),
          ),
        ]),
      );
    }
    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Center(child: BrandLogo(height: 112)),
                const SizedBox(height: 32),
                card,
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Cartunez emblem (the winged turbo) for the sidebar and other small
/// spots. [size] is its height; the wings make it about half as wide again.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: size * 1.5,
      height: size,
      child: Image.asset(dark ? 'assets/brand/cartunez-emblem-reversed.png' : 'assets/brand/cartunez-emblem.png',
          fit: BoxFit.contain, filterQuality: FilterQuality.medium, semanticLabel: 'Cartunez'),
    );
  }
}

/// The full Cartunez logo. On dark surfaces the black parts turn white.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 96, this.onDark});
  final double height;
  /// Null follows the theme.
  final bool? onDark;
  @override
  Widget build(BuildContext context) {
    final dark = onDark ?? Theme.of(context).brightness == Brightness.dark;
    return Image.asset(
      dark ? 'assets/brand/cartunez-logo-reversed.png' : 'assets/brand/cartunez-logo.png',
      key: const ValueKey('brand-logo'),
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Cartunez, get your car rolling in style',
      // On the web the file arrives a moment after the form; fade it in
      // rather than letting it pop into the reserved space.
      frameBuilder: (context, child, frame, sync) => sync
          ? child
          : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 220), curve: Curves.easeOut, child: child),
    );
  }
}
