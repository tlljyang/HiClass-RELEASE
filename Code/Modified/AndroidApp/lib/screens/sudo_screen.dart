import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/protocol.dart';
import '../providers/network_provider.dart';
import '../theme/colors.dart';
import '../widgets/status_toast.dart';

class SudoScreen extends ConsumerStatefulWidget {
  const SudoScreen({super.key});

  @override
  ConsumerState<SudoScreen> createState() => _SudoScreenState();
}

class _SudoScreenState extends ConsumerState<SudoScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<UserInfo> _allUsers = [];
  bool _isLoading = false;
  final _viewAllSearchController = TextEditingController();
  String _viewAllFilter = '';

  final _createUsernameController = TextEditingController();
  final _createPasswordController = TextEditingController();
  String _createRole = 'student';

  UserInfo? _selectedUpdateUser;
  final _updateUserSearchController = TextEditingController();
  final _updateNewUsernameController = TextEditingController();
  final _updateNewPasswordController = TextEditingController();
  String _updateRole = 'student';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshUsers());
  }

  @override
  void dispose() {
    _tabController.dispose();
    _viewAllSearchController.dispose();
    _createUsernameController.dispose();
    _createPasswordController.dispose();
    _updateUserSearchController.dispose();
    _updateNewUsernameController.dispose();
    _updateNewPasswordController.dispose();
    super.dispose();
  }

  Future<void> _refreshUsers() async {
    setState(() => _isLoading = true);
    final network = ref.read(networkServiceProvider);
    final resp = await network.listUsers();
    if (mounted) {
      setState(() {
        _allUsers = resp.status == ResponseStatus.success ? resp.users : [];
        _isLoading = false;
      });
    }
  }

  List<UserInfo> _fuzzySearch(String query) {
    final q = query.toLowerCase();
    return _allUsers.where((u) {
      return u.username.toLowerCase().contains(q) ||
          u.role.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _createUser() async {
    final username = _createUsernameController.text.trim();
    final password = _createPasswordController.text;
    if (username.isEmpty || password.isEmpty) {
      StatusToast.show(context, 'Username and password are required', isError: true);
      return;
    }
    final resp = await ref.read(networkServiceProvider).createUser(username, password, _createRole);
    if (mounted) {
      StatusToast.show(context, resp.message.isEmpty ? (resp.status == ResponseStatus.success ? 'User created' : 'Failed') : resp.message, isError: resp.status != ResponseStatus.success);
      if (resp.status == ResponseStatus.success) {
        _createUsernameController.clear();
        _createPasswordController.clear();
        setState(() => _createRole = 'student');
        _refreshUsers();
      }
    }
  }

  void _onUpdateUserSelected(UserInfo user) {
    setState(() {
      _selectedUpdateUser = user;
      _updateNewUsernameController.text = user.username;
      _updateNewPasswordController.clear();
      _updateRole = user.role;
    });
  }

  Future<void> _updateUser() async {
    final sel = _selectedUpdateUser;
    if (sel == null) {
      StatusToast.show(context, 'Please select a user first', isError: true);
      return;
    }
    final newUsername = _updateNewUsernameController.text.trim();
    final newPassword = _updateNewPasswordController.text;
    final resp = await ref.read(networkServiceProvider).updateUser(
      sel.username,
      newUsername.isEmpty ? sel.username : newUsername,
      newPassword,
      _updateRole,
    );
    if (mounted) {
      StatusToast.show(context, resp.message.isEmpty ? (resp.status == ResponseStatus.success ? 'User updated' : 'Failed') : resp.message, isError: resp.status != ResponseStatus.success);
      if (resp.status == ResponseStatus.success) {
        setState(() => _selectedUpdateUser = null);
        _updateUserSearchController.clear();
        _updateNewUsernameController.clear();
        _updateNewPasswordController.clear();
        _refreshUsers();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final username = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('HiClass', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: AppColors.darkerText)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF9C27B0),
                borderRadius: BorderRadius.circular(5),
              ),
              child: const Text('Sudo', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
        actions: [
          IconButton(onPressed: _refreshUsers, icon: const Icon(Icons.refresh), tooltip: 'Refresh'),
          IconButton(
            onPressed: () {
              ref.read(connectionProvider.notifier).disconnect();
              context.go('/login');
            },
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'View All', icon: Icon(Icons.people)),
            Tab(text: 'Create', icon: Icon(Icons.person_add)),
            Tab(text: 'Update', icon: Icon(Icons.edit)),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildViewAllTab(theme),
                _buildCreateTab(theme),
                _buildUpdateTab(theme),
              ],
            ),
    );
  }

  Widget _buildViewAllTab(ThemeData theme) {
    final q = _viewAllFilter.toLowerCase();
    var filtered = q.isEmpty
        ? _allUsers
        : _allUsers.where((u) {
            return u.username.toLowerCase().contains(q) ||
                u.role.toLowerCase().contains(q);
          }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _viewAllSearchController,
            decoration: InputDecoration(
              hintText: 'Search by username or role...',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              suffixIcon: _viewAllFilter.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _viewAllSearchController.clear();
                        setState(() => _viewAllFilter = '');
                      },
                    )
                  : null,
            ),
            onChanged: (v) => setState(() => _viewAllFilter = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  q.isEmpty ? '${_allUsers.length} user(s)' : '${filtered.length} of ${_allUsers.length}',
                  style: TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w600, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.search_off, size: 64, color: AppColors.lightText.withValues(alpha: 0.5)),
                      const SizedBox(height: 16),
                      Text('No matching users', style: theme.textTheme.titleMedium?.copyWith(color: AppColors.lightText)),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final u = filtered[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(u.username, style: TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w700, fontSize: 13)),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: u.role == 'admin'
                                    ? AppColors.btnRed.withValues(alpha: 0.15)
                                    : u.role == 'sudo'
                                        ? const Color(0xFF9C27B0).withValues(alpha: 0.15)
                                        : theme.colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                u.role,
                                style: TextStyle(
                                  color: u.role == 'admin'
                                      ? AppColors.btnRed
                                      : u.role == 'sudo'
                                          ? const Color(0xFF9C27B0)
                                          : theme.colorScheme.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCreateTab(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(Icons.person_add_outlined, color: AppColors.primary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Text('Create New User', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _createUsernameController,
                decoration: const InputDecoration(labelText: 'Username *', prefixIcon: Icon(Icons.person_outline)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _createPasswordController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password *', prefixIcon: Icon(Icons.lock_outline)),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _createRole,
                decoration: const InputDecoration(labelText: 'Role', prefixIcon: Icon(Icons.badge_outlined)),
                items: const [
                  DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  DropdownMenuItem(value: 'student', child: Text('Student')),
                ],
                onChanged: (v) { if (v != null) setState(() => _createRole = v); },
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  onPressed: _createUser,
                  icon: const Icon(Icons.person_add),
                  label: const Text('Create User'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUpdateTab(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(Icons.edit_outlined, color: AppColors.primary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Text('Update User', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 20),
              Autocomplete<UserInfo>(
                fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                  return TextField(
                    controller: controller,
                    focusNode: focusNode,
                    decoration: const InputDecoration(
                      labelText: 'Search username or role...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  );
                },
                optionsBuilder: (textEditingValue) {
                  if (textEditingValue.text.isEmpty) return const Iterable<UserInfo>.empty();
                  return _fuzzySearch(textEditingValue.text).take(10);
                },
                displayStringForOption: (u) => '${u.username} (${u.role})',
                onSelected: _onUpdateUserSelected,
              ),
              if (_selectedUpdateUser != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle, size: 16, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text(
                        '${_selectedUpdateUser!.username} (${_selectedUpdateUser!.role})',
                        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _updateNewUsernameController,
                  decoration: const InputDecoration(labelText: 'New Username', prefixIcon: Icon(Icons.person_outline)),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _updateNewPasswordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New Password',
                    hintText: '(leave empty to keep)',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _updateRole,
                  decoration: const InputDecoration(labelText: 'Role', prefixIcon: Icon(Icons.badge_outlined)),
                  items: const [
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                    DropdownMenuItem(value: 'student', child: Text('Student')),
                  ],
                  onChanged: (v) { if (v != null) setState(() => _updateRole = v); },
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _updateUser,
                    icon: const Icon(Icons.save),
                    label: const Text('Update User'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
