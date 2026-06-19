import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/script_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/script_card.dart';
import 'grading_screen.dart';

class EvaluatorHomeScreen extends StatefulWidget {
  const EvaluatorHomeScreen({super.key});

  @override
  State<EvaluatorHomeScreen> createState() => _EvaluatorHomeScreenState();
}

class _EvaluatorHomeScreenState extends State<EvaluatorHomeScreen>
    with SingleTickerProviderStateMixin {
  List<ScriptModel> _pending = [];
  List<ScriptModel> _evaluated = [];
  bool _loading = true;
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await ApiService.getAssignedScripts();
      final all = (data['scripts'] as List<dynamic>)
          .map((e) => ScriptModel.fromJson(e as Map<String, dynamic>))
          .toList();
      setState(() {
        _pending = all
            .where((s) => s.status == ScriptStatus.assigned)
            .toList();
        _evaluated = all
            .where((s) => s.status == ScriptStatus.evaluated)
            .toList();
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.read<AuthService>().user!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Evaluator Panel'),
            Text(
              user.name,
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_outlined),
            onPressed: _load,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthService>().logout(),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          tabs: [
            Tab(text: 'Pending (${_pending.length})'),
            Tab(text: 'Evaluated (${_evaluated.length})'),
          ],
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : TabBarView(
              controller: _tabs,
              children: [
                _ScriptList(
                  scripts: _pending,
                  emptyMessage: 'No scripts assigned yet',
                  emptyIcon: Icons.inbox_outlined,
                  onTap: (script) async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              GradingScreen(script: script)),
                    );
                    _load();
                  },
                ),
                _ScriptList(
                  scripts: _evaluated,
                  emptyMessage: 'No evaluated scripts yet',
                  emptyIcon: Icons.check_circle_outline,
                  onTap: null,
                ),
              ],
            ),
    );
  }
}

class _ScriptList extends StatelessWidget {
  final List<ScriptModel> scripts;
  final String emptyMessage;
  final IconData emptyIcon;
  final void Function(ScriptModel)? onTap;

  const _ScriptList({
    required this.scripts,
    required this.emptyMessage,
    required this.emptyIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (scripts.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(emptyIcon, size: 64, color: AppColors.textHint),
            const SizedBox(height: 12),
            Text(emptyMessage,
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 15)),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () async {},
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: scripts.length,
        itemBuilder: (_, i) => ScriptCard(
          script: scripts[i],
          onTap: onTap != null ? () => onTap!(scripts[i]) : null,
        ),
      ),
    );
  }
}
