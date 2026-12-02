import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_language.dart';
import 'app_shell.dart';
import 'pilot_backend.dart';
import 'pilot_recovery.dart';
import 'playtest_theme.dart';

class PilotSignIn extends StatefulWidget {
  const PilotSignIn({super.key, required this.backend});

  final PilotBackend backend;

  @override
  State<PilotSignIn> createState() => _PilotSignInState();
}

class _PilotSignInState extends State<PilotSignIn> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your invited email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.backend.signIn(_email.text.trim(), _password.text);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is PilotException
              ? error.message
              : 'Sign-in is unavailable. Try again shortly.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recover(PilotRecovery recovery) async {
    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            _RecoverPassword(recovery: recovery, email: _email.text.trim()),
      ),
    );
    if (!mounted || email == null) return;
    _email.text = email;
    _password.clear();
    setState(
      () => _error = 'Password updated. Sign in with your new password.',
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: PlaytestFrame(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AutofillGroup(
                child: GamePanel(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Ngobrol pilot',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Sign in with your invited account.',
                        style: TextStyle(color: textMuted),
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: true,
                        enableSuggestions: false,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _signIn(),
                        decoration: const InputDecoration(
                          labelText: 'Password',
                        ),
                      ),
                      if (_error case final message?) _AuthNotice(message),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy ? null : _signIn,
                        child: Text(_busy ? 'Signing in…' : 'Sign in'),
                      ),
                      if (widget.backend.recovery case final recovery?)
                        TextButton(
                          onPressed: _busy ? null : () => _recover(recovery),
                          child: const Text('Forgot password?'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

enum _SessionStatus { checking, valid, unavailable, ended }

class PilotSessionGate extends StatefulWidget {
  const PilotSessionGate({
    super.key,
    required this.backend,
    required this.homeBuilder,
  });

  final PilotBackend backend;
  final Widget Function(ValueChanged<AppLanguage>) homeBuilder;

  @override
  State<PilotSessionGate> createState() => _PilotSessionGateState();
}

class _PilotSessionGateState extends State<PilotSessionGate> {
  var _status = _SessionStatus.checking;
  var _language = AppLanguage.english;
  bool _checking = false;
  bool _signingOut = false;
  String? _notice;
  late final Timer _timer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _verify);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_verify());
      }
    });
    unawaited(_verify());
  }

  @override
  void dispose() {
    _timer.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_checking || _signingOut || _status == _SessionStatus.ended) return;
    setState(() {
      _checking = true;
      _notice = null;
    });
    _SessionStatus status;
    try {
      final valid = await widget.backend.verifySession().timeout(
        const Duration(seconds: 12),
      );
      status = valid ? _SessionStatus.valid : _SessionStatus.ended;
    } catch (_) {
      status = _SessionStatus.unavailable;
    }
    if (!mounted) return;
    setState(() {
      _status = status;
      _checking = false;
    });
  }

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await widget.backend.signOut();
    } catch (_) {
      if (mounted) {
        setState(() => _notice = 'Could not sign out. Try again.');
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final valid = _status == _SessionStatus.valid;
    // Changing this key disposes private routes and dialogs on access loss.
    return NgobrolMaterialApp(
      key: ValueKey(valid),
      language: _language,
      home: valid
          ? widget.homeBuilder((language) {
              if (_language != language) setState(() => _language = language);
            })
          : Scaffold(
              appBar: ngobrolAppBar(mode: PlayMode.pilot),
              body: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: _status == _SessionStatus.checking
                          ? const CircularProgressIndicator(
                              semanticsLabel: 'Checking pilot session',
                            )
                          : GamePanel(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _AuthNotice(
                                    _status == _SessionStatus.ended
                                        ? 'Your pilot session ended. Sign in again to open your topics.'
                                        : 'Could not verify your session. Check your connection and retry.',
                                  ),
                                  if (_notice case final notice?)
                                    _AuthNotice(notice),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      if (_status == _SessionStatus.unavailable)
                                        FilledButton(
                                          onPressed: _checking || _signingOut
                                              ? null
                                              : _verify,
                                          child: Text(
                                            _checking ? 'Checking…' : 'Retry',
                                          ),
                                        ),
                                      OutlinedButton(
                                        onPressed: _signingOut
                                            ? null
                                            : _signOut,
                                        child: Text(
                                          _status == _SessionStatus.ended
                                              ? 'Sign in again'
                                              : 'Sign out',
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _RecoverPassword extends StatefulWidget {
  const _RecoverPassword({required this.recovery, required this.email});

  final PilotRecovery recovery;
  final String email;

  @override
  State<_RecoverPassword> createState() => _RecoverPasswordState();
}

class _RecoverPasswordState extends State<_RecoverPassword> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _notice;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+$').hasMatch(email)) {
      setState(() => _notice = 'Enter your invited email address.');
      return;
    }
    await _run(() async {
      await widget.recovery.sendCode(email);
      if (!mounted) return;
      _code.clear();
      _password.clear();
      _confirmation.clear();
      setState(() => _codeSent = true);
    });
  }

  Future<void> _reset() async {
    if (_code.text.length != 6 ||
        _password.text.runes.length < 8 ||
        _password.text != _confirmation.text) {
      setState(
        () => _notice =
            'Enter the six-digit code and matching passwords of at least eight characters.',
      );
      return;
    }
    await _run(() async {
      await widget.recovery.resetPassword(
        _email.text.trim(),
        _code.text,
        _password.text,
      );
      if (mounted) Navigator.pop(context, _email.text.trim());
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      await action();
    } on PilotRecoveryException catch (error) {
      if (!mounted) return;
      setState(() {
        _notice = switch (error.issue) {
          PilotRecoveryIssue.invalidCode =>
            'That code is invalid or expired. Try again or request a new code.',
          PilotRecoveryIssue.weakPassword =>
            'Choose a stronger, different password and request a new code.',
          PilotRecoveryIssue.unavailable =>
            'The request could not be confirmed. Try again or request a new code.',
        };
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ngobrolAppBar(mode: PlayMode.pilot, title: 'Reset password'),
    body: SafeArea(
      child: PlaytestFrame(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_codeSent)
              const Text(
                'If the invited account can recover, the email contains a six-digit code.',
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              enabled: !_busy && !_codeSent,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Invited email'),
            ),
            if (_codeSent) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: const InputDecoration(labelText: 'Recovery code'),
              ),
              const SizedBox(height: 12),
              _passwordField(_password, 'New password'),
              const SizedBox(height: 12),
              _passwordField(_confirmation, 'Confirm new password'),
            ],
            if (_notice case final notice?) _AuthNotice(notice),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : (_codeSent ? _reset : _sendCode),
              child: Text(
                _busy ? 'Working…' : (_codeSent ? 'Set password' : 'Send code'),
              ),
            ),
            if (_codeSent)
              TextButton(
                onPressed: _busy ? null : _sendCode,
                child: const Text('Send a new code'),
              ),
            if (_codeSent)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _codeSent = false;
                        _notice = null;
                      }),
                child: const Text('Change email'),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _passwordField(TextEditingController controller, String label) =>
      TextField(
        controller: controller,
        enabled: !_busy,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        decoration: InputDecoration(labelText: label),
      );
}

class _AuthNotice extends StatelessWidget {
  const _AuthNotice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(text, style: const TextStyle(color: gold)),
  );
}
