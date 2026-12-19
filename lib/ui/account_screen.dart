import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../auth/scanner_session.dart';
import '../auth/sign_in_platform.dart';
import '../config/api_config.dart';
import 'strings.dart';

/// Who is signed in; official or test checks; sign out; delete my data. The
/// account itself (name, email, closing it) is managed on Zanabler only.
class AccountScreen extends StatefulWidget {
  const AccountScreen({
    super.key,
    required this.session,
    required this.platform,
    required this.zanablerUrl,
  });

  final ScannerSession session;
  final SignInPlatform platform;

  /// Zanabler's address (`https://zanabler.com`).
  final Uri zanablerUrl;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _busy = false;
  bool _changing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_sessionChanged);
    // A session restored at start-up has not asked the backend yet: getting
    // an access token refreshes it, and the answer brings the current setting
    // and whether test checks are available.
    unawaited(_refreshSetting());
  }

  Future<void> _refreshSetting() async {
    try {
      await widget.session.accessToken();
    } on Object {
      // No connection: the stored copy stays, and changing it will say so.
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (mounted) setState(() {});
  }

  /// Test checks are asked for first; going back to official checks is not.
  Future<void> _setTestChecks(bool on) async {
    if (on) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(S.testChecksConfirmTitle),
          content: const Text(S.testChecksConfirmBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(S.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(S.testChecksConfirm),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _changing = true;
      _error = null;
    });
    final result = await widget.session.chooseEnvironment(
      on ? ApiEnvironment.sandbox : ApiEnvironment.production,
    );
    if (!mounted) return;
    setState(() {
      _changing = false;
      _error = switch (result) {
        EnvironmentChoice.changed => null,
        EnvironmentChoice.unavailable => S.testChecksUnavailable,
        EnvironmentChoice.failed => S.environmentChangeFailed,
      };
    });
  }

  Uri _zanabler(String path) => widget.zanablerUrl.replace(path: path);

  Future<void> _open(Uri uri) async {
    final opened = await widget.platform.openExternal(uri);
    if (!opened && mounted) setState(() => _error = S.openFailed);
  }

  // When the session ends, the app closes this screen and shows sign-in.
  Future<void> _signOut() async {
    setState(() => _busy = true);
    await widget.session.signOut();
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(S.deleteTitle),
        content: const Text(S.deleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(S.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(S.deleteConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.session.deleteMyData();
    if (!mounted || result == DeleteResult.deleted) return;
    setState(() {
      _busy = false;
      _error = S.deleteFailed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = widget.session.state;
    final name = state is SignedIn ? state.name : '';
    final testChecks =
        state is SignedIn && state.environment == ApiEnvironment.sandbox;
    // Test checks can always be turned off; turned on only while available.
    final canSwitch = !_changing &&
        !_busy &&
        state is SignedIn &&
        (testChecks || state.sandboxAvailable);
    return Scaffold(
      appBar: AppBar(title: const Text(S.account)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              children: [
                Icon(Icons.account_circle,
                    size: 48, color: theme.colorScheme.primary),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    S.signedInAs(name),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(S.accountManagedOnZanabler, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => unawaited(_open(_zanabler('/en/account'))),
                icon: const Icon(Icons.open_in_new),
                label: const Text(S.manageAccount),
              ),
            ),
            const SizedBox(height: 24),
            Text(S.checksTitle, style: theme.textTheme.titleMedium),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                testChecks ? Icons.science_outlined : Icons.verified_outlined,
              ),
              title: const Text(S.testChecksSwitch),
              subtitle: Text(
                testChecks
                    ? S.testChecksOn
                    : (state is SignedIn && !state.sandboxAvailable)
                        ? S.testChecksUnavailable
                        : S.testChecksOff,
              ),
              value: testChecks,
              onChanged: canSwitch
                  ? (on) => unawaited(_setTestChecks(on))
                  : null,
            ),
            if (_changing) const LinearProgressIndicator(),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Card(
                  color: theme.colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _error!,
                      style:
                          TextStyle(color: theme.colorScheme.onErrorContainer),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 32),
            if (_busy)
              const Center(child: CircularProgressIndicator())
            else ...[
              OutlinedButton.icon(
                onPressed: () => unawaited(_signOut()),
                icon: const Icon(Icons.logout),
                label: const Text(S.signOut),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
              const SizedBox(height: 32),
              const Divider(),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => unawaited(_delete()),
                icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
                label: Text(
                  S.deleteMyData,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  side: BorderSide(color: theme.colorScheme.error),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () =>
                      unawaited(_open(_zanabler('/en/account/close'))),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text(S.closeZanablerAccount),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
