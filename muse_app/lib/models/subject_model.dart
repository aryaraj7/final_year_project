class SubjectModel {
  final String id;
  final String code;
  final String name;
  final int maxMarks;
  final int questionCount;

  const SubjectModel({
    required this.id,
    required this.code,
    required this.name,
    required this.maxMarks,
    required this.questionCount,
  });

  factory SubjectModel.fromJson(Map<String, dynamic> json) {
    return SubjectModel(
      id: json['id'] as String,
      code: json['code'] as String,
      name: json['name'] as String,
      maxMarks: json['max_marks'] as int? ?? 100,
      questionCount: json['question_count'] as int? ?? 10,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'name': name,
        'max_marks': maxMarks,
        'question_count': questionCount,
      };
}
