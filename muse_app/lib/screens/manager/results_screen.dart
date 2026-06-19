import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../services/api_service.dart';
import '../../theme/app_theme.dart';

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key});

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  List<Map<String, dynamic>> _subjects = [];
  bool _loading = true;
  final Set<String> _downloading = {};
  List<Map<String, dynamic>> _allScripts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiService.getSubjects(),
        ApiService.getAllScripts(),
      ]);
      setState(() {
        _subjects = List<Map<String, dynamic>>.from(
            results[0]['subjects'] as List<dynamic>);
        _allScripts = List<Map<String, dynamic>>.from(
            results[1]['scripts'] as List<dynamic>);
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _downloadCsv(String subjectCode) async {
    setState(() => _downloading.add(subjectCode));
    try {
      final bytes = await ApiService.downloadResults(subjectCode);
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/results_$subjectCode.csv');
      await file.writeAsBytes(bytes);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Results saved to ${file.path}'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Download failed. Ensure all scripts are evaluated first.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      setState(() => _downloading.remove(subjectCode));
    }
  }

  int _evaluatedCount(String code) {
    return _allScripts
        .where((s) =>
            s['subject_code'] == code && s['status'] == 'evaluated')
        .length;
  }

  int _totalCount(String code) {
    return _allScripts.where((s) => s['subject_code'] == code).length;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Results'),
        actions: [
          IconButton(
              icon: const Icon(Icons.refresh_outlined), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : RefreshIndicator(
              onRefresh: _load,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.infoSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: AppColors.info.withOpacity(0.2)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline,
                              color: AppColors.info, size: 18),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Download is available once all scripts for a subject are evaluated. Results are de-anonymised and exported as CSV.',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                  height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Subject-wise Results',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_subjects.isEmpty)
                      const Center(
                          child: Text('No subjects found',
                              style: TextStyle(
                                  color: AppColors.textSecondary)))
                    else
                      ..._subjects.map((s) {
                        final code = s['code'] as String;
                        final eval = _evaluatedCount(code);
                        final total = _totalCount(code);
                        final ready = total > 0 && eval == total;
                        final isDownloading = _downloading.contains(code);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: ready
                                  ? AppColors.success.withOpacity(0.3)
                                  : AppColors.border,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: ready
                                          ? AppColors.successSurface
                                          : AppColors.warningSurface,
                                      borderRadius:
                                          BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      code,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        color: ready
                                            ? AppColors.success
                                            : AppColors.warning,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      s['name'] as String? ?? code,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (ready)
                                    isDownloading
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: AppColors.success,
                                            ),
                                          )
                                        : IconButton(
                                            onPressed: () =>
                                                _downloadCsv(code),
                                            icon: const Icon(
                                                Icons.download_outlined,
                                                color: AppColors.success),
                                            tooltip: 'Download CSV',
                                          ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius:
                                          BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: total == 0
                                            ? 0
                                            : eval / total,
                                        backgroundColor:
                                            AppColors.surfaceVariant,
                                        color: ready
                                            ? AppColors.success
                                            : AppColors.primary,
                                        minHeight: 6,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '$eval/$total evaluated',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                              if (!ready && total > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    '${total - eval} script(s) still pending evaluation',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.warning),
                                  ),
                                ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
    );
  }
}
