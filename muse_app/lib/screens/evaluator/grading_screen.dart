import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'dart:io';

import '../../models/script_model.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/custom_button.dart';

class GradingScreen extends StatefulWidget {
  final ScriptModel script;

  const GradingScreen({super.key, required this.script});

  @override
  State<GradingScreen> createState() => _GradingScreenState();
}

class _GradingScreenState extends State<GradingScreen> {
  // PDF state
  File? _pdfFile;
  bool _loadingPdf = true;
  String? _pdfError;

  // Marks controllers
  final List<TextEditingController> _markCtrl = [];
  final List<int> _maxMarks = [];
  final int _questionCount = 10;
  bool _submitting = false;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _loadPdf();
    _initMarksFields();
  }

  @override
  void dispose() {
    for (final c in _markCtrl) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPdf() async {
    try {
      final url = ApiService.getPdfViewUrl(widget.script.maskingId);
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final dir = await getTemporaryDirectory();
        final file = File(
            '${dir.path}/script_${widget.script.maskingId}.pdf');
        await file.writeAsBytes(response.bodyBytes);
        setState(() {
          _pdfFile = file;
          _loadingPdf = false;
        });
      } else {
        setState(() {
          _pdfError = 'Failed to load script (${response.statusCode})';
          _loadingPdf = false;
        });
      }
    } catch (e) {
      setState(() {
        _pdfError = 'Cannot load script PDF. Check connection.';
        _loadingPdf = false;
      });
    }
  }

  void _initMarksFields() {
    _markCtrl.clear();
    _maxMarks.clear();
    // Default: 10 questions, 10 marks each
    for (int i = 0; i < _questionCount; i++) {
      _markCtrl.add(TextEditingController());
      _maxMarks.add(10);
    }
  }

  int get _calculatedTotal {
    int total = 0;
    for (final ctrl in _markCtrl) {
      total += int.tryParse(ctrl.text) ?? 0;
    }
    return total;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);

    final questionMarks = List.generate(
      _questionCount,
      (i) => {
        'question_no': i + 1,
        'marks_obtained': int.parse(_markCtrl[i].text),
        'max_marks': _maxMarks[i],
      },
    );

    try {
      await ApiService.submitMarks(widget.script.id, questionMarks);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Marks submitted! Total: $_calculatedTotal'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)),
          ),
        );
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      setState(() => _submitting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: AppColors.error),
        );
      }
    } catch (_) {
      setState(() => _submitting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Submission failed. Try again.'),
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Grade Script'),
            Text(
              'ID: ${widget.script.maskingId.substring(0, 8).toUpperCase()}',
              style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                  fontFamily: 'monospace'),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // PDF Viewer
          Expanded(
            flex: 3,
            child: Container(
              color: Colors.grey.shade200,
              child: _loadingPdf
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                              color: AppColors.primary),
                          SizedBox(height: 12),
                          Text('Decrypting and loading script…',
                              style: TextStyle(
                                  color: AppColors.textSecondary)),
                        ],
                      ),
                    )
                  : _pdfError != null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.error_outline,
                                  color: AppColors.error, size: 48),
                              const SizedBox(height: 8),
                              Text(_pdfError!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: AppColors.textSecondary)),
                            ],
                          ),
                        )
                      : PDFView(
                          filePath: _pdfFile!.path,
                          enableSwipe: true,
                          swipeHorizontal: false,
                          autoSpacing: true,
                          pageFling: true,
                        ),
            ),
          ),
          const Divider(height: 1),
          // Marks entry form
          Expanded(
            flex: 2,
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  // Total bar
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    color: AppColors.surface,
                    child: Row(
                      children: [
                        const Text(
                          'Total Marks:',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                            fontSize: 15,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.primarySurface,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$_calculatedTotal / ${_maxMarks.fold(0, (a, b) => a + b)}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  // Question marks list
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _questionCount,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _QuestionMarkRow(
                        questionNo: i + 1,
                        maxMarks: _maxMarks[i],
                        controller: _markCtrl[i],
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ),
                  // Submit button
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
                      border: Border(
                          top: BorderSide(color: AppColors.border)),
                    ),
                    child: PrimaryButton(
                      label: 'Submit & Lock Evaluation',
                      isLoading: _submitting,
                      onPressed: _submit,
                      icon: Icons.check_circle_outline,
                      color: AppColors.success,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestionMarkRow extends StatelessWidget {
  final int questionNo;
  final int maxMarks;
  final TextEditingController controller;
  final void Function(String) onChanged;

  const _QuestionMarkRow({
    required this.questionNo,
    required this.maxMarks,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.primarySurface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              'Q$questionNo',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text('Question $questionNo',
              style: const TextStyle(
                  fontSize: 13, color: AppColors.textPrimary)),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 80,
          child: TextFormField(
            controller: controller,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontWeight: FontWeight.w700, color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: '0',
              hintStyle:
                  const TextStyle(color: AppColors.textHint),
              suffixText: '/$maxMarks',
              suffixStyle: const TextStyle(
                  fontSize: 11, color: AppColors.textSecondary),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              filled: true,
              fillColor: AppColors.surfaceVariant,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide:
                    const BorderSide(color: AppColors.primary, width: 2),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.error),
              ),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Required';
              final marks = int.tryParse(v);
              if (marks == null || marks < 0) return 'Invalid';
              if (marks > maxMarks) return '>$maxMarks';
              return null;
            },
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
