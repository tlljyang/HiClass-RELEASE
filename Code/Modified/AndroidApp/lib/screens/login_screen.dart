import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/app_config.dart';
import '../models/protocol.dart';
import '../providers/network_provider.dart';
import '../theme/colors.dart';
import '../widgets/status_toast.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _ipController = TextEditingController(text: AppConfig.defaultIp);
  final _portController = TextEditingController(text: AppConfig.defaultPort.toString());
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isConnected = false;
  bool _isConnecting = false;
  bool _isLoggingIn = false;

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() => _isConnecting = true);
    final ip = _ipController.text.trim();
    final port = int.tryParse(_portController.text.trim()) ?? AppConfig.defaultPort;
    final notifier = ref.read(connectionProvider.notifier);
    final ok = await notifier.connect(ip, port);
    if (mounted) {
      setState(() {
        _isConnected = ok;
        _isConnecting = false;
      });
      if (!ok) {
        StatusToast.show(context, 'Failed to connect to server', isError: true);
      }
    }
  }

  Future<void> _login() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text.trim();
    if (username.isEmpty || password.isEmpty) {
      StatusToast.show(context, 'Please enter username and password', isError: true);
      return;
    }

    setState(() => _isLoggingIn = true);
    final network = ref.read(networkServiceProvider);
    final resp = await network.login(username, password);

    if (!mounted) return;

    setState(() => _isLoggingIn = false);

    if (resp.status == ResponseStatus.success) {
      ref.read(currentUserProvider.notifier).state = network.currentUser;
      ref.read(currentRoleProvider.notifier).state = network.currentRole;

      network.onDataChanged = () {
        if (mounted) {
          StatusToast.show(context, 'Server data changed - refresh recommended');
        }
      };

      network.onBlockChanged = () {
        if (mounted) {
          StatusToast.show(context, 'Block list updated by another session');
        }
      };

      if (network.currentRole == 'admin') {
        context.go('/admin');
      } else if (network.currentRole == 'sudo') {
        context.go('/sudo');
      } else {
        context.go('/query');
      }
    } else {
      StatusToast.show(context, resp.message.isEmpty ? 'Login failed' : resp.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.primary, AppColors.primaryDark],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.3),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.school_rounded, size: 40, color: Colors.white),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'HiClass',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.darkerText,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Course Timetable Inquiry',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.lightText,
                    ),
                  ),
                  const SizedBox(height: 40),

                  Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.cloud_outlined, size: 20, color: AppColors.primary),
                              const SizedBox(width: 8),
                              Text('Server Connection', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                            ],
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _ipController,
                            decoration: const InputDecoration(
                              labelText: 'Server IP',
                              prefixIcon: Icon(Icons.dns_outlined),
                            ),
                            enabled: !_isConnected,
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _portController,
                            decoration: const InputDecoration(
                              labelText: 'Port',
                              prefixIcon: Icon(Icons.numbers),
                            ),
                            keyboardType: TextInputType.number,
                            enabled: !_isConnected,
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 48,
                            child: FilledButton(
                              onPressed: _isConnecting ? null : (_isConnected ? null : _connect),
                              child: _isConnecting
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(_isConnected ? Icons.check_circle : Icons.power_settings_new, size: 18),
                                        const SizedBox(width: 8),
                                        Text(_isConnected ? 'Connected' : 'Connect'),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  AnimatedOpacity(
                    opacity: _isConnected ? 1.0 : 0.5,
                    duration: const Duration(milliseconds: 300),
                    child: Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.person_outline, size: 20, color: AppColors.primary),
                                const SizedBox(width: 8),
                                Text('Login', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                              ],
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _usernameController,
                              decoration: const InputDecoration(
                                labelText: 'Username',
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                              enabled: _isConnected,
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _passwordController,
                              decoration: const InputDecoration(
                                labelText: 'Password',
                                prefixIcon: Icon(Icons.lock_outline),
                              ),
                              obscureText: true,
                              enabled: _isConnected,
                              onSubmitted: (_) => _login(),
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              height: 48,
                              child: FilledButton(
                                onPressed: _isConnected && !_isLoggingIn ? _login : null,
                                child: _isLoggingIn
                                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.login, size: 18),
                                          SizedBox(width: 8),
                                          Text('Login'),
                                        ],
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
