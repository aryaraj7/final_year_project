enum ScriptStatus { unassigned, assigned, evaluated }

class ScriptModel {
  final String id;
  final String maskingId;
  final String subjectCode;
  final String subjectName;
  final ScriptStatus status;
  final String? evaluatorId;
  final String? evaluatorName;
  final int? totalMarks;
  final List<QuestionMark> questionMarks;
  final String uploadedBy;
  final DateTime uploadedAt;
  final DateTime? evaluatedAt;

  const ScriptModel({
    required this.id,
    required this.maskingId,
    required this.subjectCode,
    required this.subjectName,
    required this.status,
    this.evaluatorId,
    this.evaluatorName,
    this.totalMarks,
    this.questionMarks = const [],
    required this.uploadedBy,
    required this.uploadedAt,
    this.evaluatedAt,
  });

  factory ScriptModel.fromJson(Map<String, dynamic> json) {
    return ScriptModel(
      id: json['id'] as String,
      maskingId: json['masking_id'] as String,
      subjectCode: json['subject_code'] as String,
      subjectName: json['subject_name'] as String? ?? json['subject_code'] as String,
      status: _statusFromString(json['status'] as String),
      evaluatorId: json['evaluator_id'] as String?,
      evaluatorName: json['evaluator_name'] as String?,
      totalMarks: json['total_marks'] as int?,
      questionMarks: (json['question_marks'] as List<dynamic>?)
              ?.map((e) => QuestionMark.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      uploadedBy: json['uploaded_by'] as String,
      uploadedAt: DateTime.parse(json['uploaded_at'] as String),
      evaluatedAt: json['evaluated_at'] != null
          ? DateTime.parse(json['evaluated_at'] as String)
          : null,
    );
  }

  static ScriptStatus _statusFromString(String s) {
    switch (s.toLowerCase()) {
      case 'assigned':
        return ScriptStatus.assigned;
      case 'evaluated':
        return ScriptStatus.evaluated;
      default:
        return ScriptStatus.unassigned;
    }
  }

  String get statusLabel {
    switch (status) {
      case ScriptStatus.unassigned:
        return 'Unassigned';
      case ScriptStatus.assigned:
        return 'Pending';
      case ScriptStatus.evaluated:
        return 'Evaluated';
    }
  }
}

class QuestionMark {
  final int questionNo;
  final int marksObtained;
  final int maxMarks;

  const QuestionMark({
    required this.questionNo,
    required this.marksObtained,
    required this.maxMarks,
  });

  factory QuestionMark.fromJson(Map<String, dynamic> json) {
    return QuestionMark(
      questionNo: json['question_no'] as int,
      marksObtained: json['marks_obtained'] as int,
      maxMarks: json['max_marks'] as int,
    );
  }

  Map<String, dynamic> toJson() => {
        'question_no': questionNo,
        'marks_obtained': marksObtained,
        'max_marks': maxMarks,
      };
}
