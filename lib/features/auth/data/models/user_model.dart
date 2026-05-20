import '../../domain/entities/user_entity.dart';

class UserModel extends UserEntity {
  const UserModel({
    required super.name,
    required super.email,
    required super.token,
    required super.vendorId,
  });

  /// Parses the legacy `/gl-dialer/login` response:
  /// `{ "name": "...", "email": "...", "token": "...", "vendor_id": 12345 }`
  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      token: (json['token'] ?? '').toString(),
      vendorId: _parseInt(json['vendor_id']),
    );
  }

  static int _parseInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'email': email,
      'token': token,
      'vendor_id': vendorId,
    };
  }

  factory UserModel.fromEntity(UserEntity entity) {
    return UserModel(
      name: entity.name,
      email: entity.email,
      token: entity.token,
      vendorId: entity.vendorId,
    );
  }

  UserModel copyWith({
    String? name,
    String? email,
    String? token,
    int? vendorId,
  }) {
    return UserModel(
      name: name ?? this.name,
      email: email ?? this.email,
      token: token ?? this.token,
      vendorId: vendorId ?? this.vendorId,
    );
  }
}
