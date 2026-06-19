import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/custom_button.dart';

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  final TextEditingController _idController = TextEditingController();
  final List<File> _pages = [];
  File? _pickedPdf; // direct PDF upload (overrides images)
  final ImagePicker _picker = ImagePicker();
  String? _selectedSubject;
  List<Map<String, dynamic>> _subjects = [];
  bool _loadingSubjects = true;
  bool _uploading = false;
  double _uploadProgress = 0;

  @override
  void initState() {
    super.initState();
    _loadSubjects();
  }

  @override
  void dispose() {
    _idController.dispose();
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

  Future<void> _capturePhoto() async {
    if (_pages.length >= 30) {
      _snack('Maximum 30 pages allowed per script');
      return;
    }
    final xfile = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
    );
    if (xfile != null) {
      setState(() {
        _pickedPdf = null;
        _pages.add(File(xfile.path));
      });
    }
  }

  Future<void> _pickFromGallery() async {
    final files = await _picker.pickMultiImage(imageQuality: 85);
    if (files.isEmpty) return;
    setState(() {
      _pickedPdf = null;
      for (final f in files) {
        if (_pages.length >= 30) break;
        _pages.add(File(f.path));
      }
    });
  }

  Future<void> _pickPdf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    final path = result?.files.single.path;
    if (path == null) return;
    setState(() {
      _pages.clear();
      _pickedPdf = File(path);
    });
  }

  void _showSourceSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            _sourceTile(Icons.camera_alt_outlined, 'Take Photo',
                'Capture a page with the camera', () {
              Navigator.pop(context);
              _capturePhoto();
            }),
            _sourceTile(Icons.photo_library_outlined, 'Choose from Gallery',
                'Pick existing image(s)', () {
              Navigator.pop(context);
              _pickFromGallery();
            }),
            _sourceTile(Icons.picture_as_pdf_outlined, 'Upload PDF',
                'Select a ready-made PDF file', () {
              Navigator.pop(context);
              _pickPdf();
            }),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _sourceTile(
      IconData icon, String title, String subtitle, VoidCallback onTap) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.primarySurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: AppColors.primary),
      ),
      title: Text(title,
          style: const TextStyle(
              fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
      subtitle: Text(subtitle,
          style: const TextStyle(
              fontSize: 12, color: AppColors.textSecondary)),
      onTap: onTap,
    );
  }

  Future<void> _removePage(int index) async {
    setState(() => _pages.removeAt(index));
  }

  Future<void> _upload() async {
    final scriptId = _idController.text.trim();
    if (scriptId.isEmpty) {
      _snack('Please enter the booklet / script ID');
      return;
    }
    if (_selectedSubject == null) {
      _snack('Please select a subject');
      return;
    }
    if (_pickedPdf == null && _pages.isEmpty) {
      _snack('Add at least one page or select a PDF');
      return;
    }

    setState(() {
      _uploading = true;
      _uploadProgress = 0.1;
    });

    File? builtPdf;
    try {
      File pdfToUpload;
      if (_pickedPdf != null) {
        pdfToUpload = _pickedPdf!;
        setState(() => _uploadProgress = 0.5);
      } else {
        // Build PDF from captured/picked images
        final doc = pw.Document();
        for (final imageFile in _pages) {
          final bytes = await imageFile.readAsBytes();
          final image = pw.MemoryImage(bytes);
          doc.addPage(
            pw.Page(
              pageFormat: PdfPageFormat.a4,
              build: (_) => pw.FullPage(
                ignoreMargins: true,
                child: pw.Image(image, fit: pw.BoxFit.contain),
              ),
            ),
          );
        }
        setState(() => _uploadProgress = 0.4);
        final tempDir = await getTemporaryDirectory();
        builtPdf = File(
            '${tempDir.path}/script_${scriptId}_${DateTime.now().millisecondsSinceEpoch}.pdf');
        await builtPdf.writeAsBytes(await doc.save());
        pdfToUpload = builtPdf;
        setState(() => _uploadProgress = 0.6);
      }

      await ApiService.uploadScript(
        pdfFile: pdfToUpload,
        subjectCode: _selectedSubject!,
        barcodeId: scriptId,
      );

      setState(() => _uploadProgress = 1.0);
      await builtPdf?.delete();

      if (mounted) {
        _snack('Script uploaded and encrypted successfully!',
            color: AppColors.success);
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      setState(() => _uploading = false);
      _snack(e.message);
    } catch (e) {
      setState(() => _uploading = false);
      _snack('Upload failed. Check your connection and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Upload Script'),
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
                  // Manual Booklet / Script ID
                  const Text('Booklet / Script ID',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _idController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      hintText: 'e.g. ROLL-2024-001',
                      prefixIcon: const Icon(Icons.tag, size: 20),
                      filled: true,
                      fillColor: AppColors.surfaceVariant,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Subject selector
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
                          onChanged: (v) =>
                              setState(() => _selectedSubject = v),
                        ),
                  const SizedBox(height: 20),
                  // Pages / PDF header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _pickedPdf != null
                            ? 'PDF Selected'
                            : 'Pages (${_pages.length})',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _showSourceSheet,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_pickedPdf != null)
                    _PdfTile(
                      file: _pickedPdf!,
                      onRemove: () => setState(() => _pickedPdf = null),
                    )
                  else if (_pages.isEmpty)
                    GestureDetector(
                      onTap: _showSourceSheet,
                      child: Container(
                        height: 160,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.upload_file_outlined,
                                size: 40, color: AppColors.textHint),
                            SizedBox(height: 8),
                            Text(
                              'Tap to add photos, gallery images, or a PDF',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        childAspectRatio: 0.75,
                      ),
                      itemCount: _pages.length,
                      itemBuilder: (_, i) => _PageThumbnail(
                        file: _pages[i],
                        pageNum: i + 1,
                        onDelete: () => _removePage(i),
                      ),
                    ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
          // Upload footer
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: _uploading
                ? Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: _uploadProgress,
                          backgroundColor: AppColors.surfaceVariant,
                          color: AppColors.primary,
                          minHeight: 10,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _uploadProgress < 0.5
                            ? 'Preparing…'
                            : _uploadProgress < 0.9
                                ? 'Encrypting & uploading…'
                                : 'Finalising…',
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.textSecondary),
                      ),
                    ],
                  )
                : PrimaryButton(
                    label: 'Encrypt & Upload Script',
                    onPressed: _upload,
                    icon: Icons.cloud_upload_outlined,
                  ),
          ),
        ],
      ),
    );
  }
}

class _PdfTile extends StatelessWidget {
  final File file;
  final VoidCallback onRemove;

  const _PdfTile({required this.file, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final name = file.path.split('/').last;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.picture_as_pdf, color: AppColors.error, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _PageThumbnail extends StatelessWidget {
  final File file;
  final int pageNum;
  final VoidCallback onDelete;

  const _PageThumbnail({
    required this.file,
    required this.pageNum,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.file(
            file,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
          ),
        ),
        Positioned(
          left: 6,
          bottom: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'P$pageNum',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600),
            ),
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: GestureDetector(
            onTap: onDelete,
            child: Container(
              width: 24,
              height: 24,
              decoration: const BoxDecoration(
                color: AppColors.error,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 14, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}
