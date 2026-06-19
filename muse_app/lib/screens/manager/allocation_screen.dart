import 'package:flutter/material.dart';

import '../../models/script_model.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/script_card.dart';

class AllocationScreen extends StatefulWidget {
  const AllocationScreen({super.key});

  @override
  State<AllocationScreen> createState() => _AllocationScreenState();
}

class _AllocationScreenState extends State<AllocationScreen> {
  List<ScriptModel> _scripts = [];
  List<Map<String, dynamic>> _evaluators = [];
  final Set<String> _selected = {};
  String? _selectedEvaluator;
  bool _loading = true;
  bool _allocating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiService.getUnassignedScripts(),
        ApiService.getUsers(),
      ]);
      final scriptData = results[0];
      final userData = results[1];
      setState(() {
        _scripts = (scriptData['scripts'] as List<dynamic>)
            .map((e) => ScriptModel.fromJson(e as Map<String, dynamic>))
            .toList();
        _evaluators = (userData['users'] as List<dynamic>)
            .where((u) =>
                (u as Map<String, dynamic>)['role'] == 'evaluator' &&
                u['is_active'] == true)
            .map((u) => u as Map<String, dynamic>)
            .toList();
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _allocate() async {
    if (_selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select at least one script'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }
    if (_selectedEvaluator == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select an evaluator'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }
    setState(() => _allocating = true);
    try {
      await ApiService.allocateScripts(
          _selected.toList(), _selectedEvaluator!);
      setState(() {
        _selected.clear();
        _selectedEvaluator = null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Scripts allocated successfully!'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      await _load();
    } catch (e) {
      setState(() => _allocating = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Allocation failed: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Allocate Scripts'),
        actions: [
          IconButton(
              icon: const Icon(Icons.refresh_outlined), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : Column(
              children: [
                // Evaluator picker + allocate
                Container(
                  padding: const EdgeInsets.all(16),
                  color: AppColors.surface,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.info_outline,
                              size: 14, color: AppColors.textSecondary),
                          const SizedBox(width: 6),
                          Text(
                            '${_selected.length} script(s) selected',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const Spacer(),
                          if (_selected.isNotEmpty)
                            TextButton(
                              onPressed: () => setState(() => _selected.clear()),
                              child: const Text('Clear'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _selectedEvaluator,
                              hint: const Text('Select evaluator',
                                  style: TextStyle(fontSize: 13)),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: AppColors.surfaceVariant,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(
                                      color: AppColors.border),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(
                                      color: AppColors.border),
                                ),
                              ),
                              items: _evaluators
                                  .map((e) => DropdownMenuItem(
                                        value: e['id'] as String,
                                        child: Text(
                                          '${e['name']} (${e['subject_code'] ?? 'All'})',
                                          style:
                                              const TextStyle(fontSize: 13),
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => _selectedEvaluator = v),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton(
                            onPressed: _allocating ? null : _allocate,
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 14),
                            ),
                            child: _allocating
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Text('Allocate'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                // Scripts list
                Expanded(
                  child: _scripts.isEmpty
                      ? const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_outline,
                                  size: 64, color: AppColors.success),
                              SizedBox(height: 12),
                              Text('All scripts are assigned!',
                                  style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 15)),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _scripts.length,
                          itemBuilder: (_, i) => ScriptCard(
                            script: _scripts[i],
                            selectable: true,
                            isSelected:
                                _selected.contains(_scripts[i].id),
                            onToggleSelect: () {
                              setState(() {
                                if (_selected.contains(_scripts[i].id)) {
                                  _selected.remove(_scripts[i].id);
                                } else {
                                  _selected.add(_scripts[i].id);
                                }
                              });
                            },
                          ),
                        ),
                ),
              ],
            ),
    );
  }
}
