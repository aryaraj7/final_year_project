enum UserRole { scanner, evaluator, manager }

class UserModel {
  final String id;
  final String name;
  final String email;
  final UserRole role;
  final String? subjectCode;
  final bool isActive;
  final String token;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.subjectCode,
    required this.isActive,
    required this.token,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
      role: _roleFromString(json['role'] as String),
      subjectCode: json['subject_code'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      token: json['token'] as String? ?? '',
    );
  }

  static UserRole _roleFromString(String role) {
    switch (role.toLowerCase()) {
      case 'scanner':
        return UserRole.scanner;
      case 'evaluator':
        return UserRole.evaluator;
      case 'manager':
        return UserRole.manager;
      default:
        return UserRole.scanner;
    }
  }

  String get roleLabel {
    switch (role) {
      case UserRole.scanner:
        return 'Scanner';
      case UserRole.evaluator:
        return 'Evaluator';
      case UserRole.manager:
        return 'Manager';
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role.name,
        'subject_code': subjectCode,
        'is_active': isActive,
        'token': token,
      };
}
