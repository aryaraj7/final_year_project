import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/custom_button.dart';

class _AnswerRow {
  final TextEditingController answer;
  final TextEditingController marks;
  _AnswerRow({String answer = '', String marks = ''})
      : answer = TextEditingController(text: answer),
        marks = TextEditingController(text: marks);

  void dispose() {
    answer.dispose();
    marks.dispose();
  }
}

class AnswerKeyScreen extends StatefulWidget {
  const AnswerKeyScreen({super.key});

  @override
  State<AnswerKeyScreen> createState() => _AnswerKeyScreenState();
}

class _AnswerKeyScreenState extends State<AnswerKeyScreen> {
  List<Map<String, dynamic>> _subjects = [];
  String? _selectedSubject;
  final List<_AnswerRow> _rows = [];
  bool _loadingSubjects = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadSubjects();
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSubjects() async {
    try {
      final data = await ApiService.getSubjects();
      setState(() {
        _subjects = List<Map<String, dynamic>>.from(
            data['subjects'] as List<dynamic>);
        _loadingSubjects = false;
      });
    } catch (_) {
      setState(() => _loadingSubjects = false);
    }
  }

  void _onSubjectChanged(String? code) {
    if (code == null) return;
    // Load that subject's existing answer key into editable rows
    for (final r in _rows) {
      r.dispose();
    }
    _rows.clear();
    final subject = _subjects.firstWhere(
      (s) => s['code'] == code,
      orElse: () => <String, dynamic>{},
    );
    final key = subject['answer_key'];
    if (key is List && key.isNotEmpty) {
      for (final item in key) {
        _rows.add(_AnswerRow(
          answer: (item['answer'] ?? '').toString(),
          marks: (item['marks'] ?? '').toString(),
        ));
      }
    } else {
      _rows.add(_AnswerRow());
    }
    setState(() => _selectedSubject = code);
  }

  void _addRow() => setState(() => _rows.add(_AnswerRow()));

  void _removeRow(int i) {
    _rows[i].dispose();
    setState(() => _rows.removeAt(i));
  }

  void _snack(String msg, {Color color = AppColors.error}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  double get _totalMarks {
    double t = 0;
    for (final r in _rows) {
      t += double.tryParse(r.marks.text.trim()) ?? 0;
    }
    return t;
  }

  Future<void> _save() async {
    if (_selectedSubject == null) {
      _snack('Please select a subject');
      return;
    }
    final payload = <Map<String, dynamic>>[];
    for (var i = 0; i < _rows.length; i++) {
      final ans = _rows[i].answer.text.trim();
      final marks = double.tryParse(_rows[i].marks.text.trim()) ?? 0;
      if (ans.isEmpty) continue;
      payload.add({'q': i + 1, 'answer': ans, 'marks': marks});
    }
    if (payload.isEmpty) {
      _snack('Add at least one answer with text');
      return;
    }

    setState(() => _saving = true);
    try {
      await ApiService.saveAnswerKey(_selectedSubject!, payload);
      await _loadSubjects(); // refresh cached answer_key
      if (mounted) {
        _snack('Answer key saved (${payload.length} questions)',
            color: AppColors.success);
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Failed to save. Check your connection.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Answer Key'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Subject',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary)),
                  const SizedBox(height: 6),
                  _loadingSubjects
                      ? const LinearProgressIndicator()
                      : DropdownButtonFormField<String>(
                          value: _selectedSubject,
                          hint: const Text('Select subject'),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: AppColors.surfaceVariant,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: AppColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: AppColors.border),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 14),
                          ),
                          items: _subjects
                              .map(
                                (s) => DropdownMenuItem(
                                  value: s['code'] as String,
                                  child: Text('${s['code']} – ${s['name']}',
                                      style: const TextStyle(fontSize: 14)),
                                ),
                              )
                              .toList(),
                          onChanged: _onSubjectChanged,
                        ),
                  const SizedBox(height: 20),
                  if (_selectedSubject != null) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Questions (${_rows.length})',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          'Total: ${_totalMarks.toStringAsFixed(_totalMarks % 1 == 0 ? 0 : 1)} marks',
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...List.generate(_rows.length, (i) => _buildRow(i)),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _addRow,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add Question'),
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: _saving
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary))
                : PrimaryButton(
                    label: 'Save Answer Key',
                    onPressed: _selectedSubject == null ? null : _save,
                    icon: Icons.save_outlined,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(int i) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: AppColors.primarySurface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text('${i + 1}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              children: [
                TextField(
                  controller: _rows[i].answer,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Answer / key points',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: _rows[i].marks,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Marks',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: AppColors.error),
                      onPressed: () => _removeRow(i),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
