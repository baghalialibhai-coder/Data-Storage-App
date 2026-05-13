class UserModel {
  String name;
  String email;
  String phone;
  bool isApproved;

  UserModel({
    required this.name,
    required this.email,
    required this.phone,
    this.isApproved = false, // default = pending
  });

  // Convert UserModel to Map for Firestore
  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'email': email,
      'phone': phone,
      'isApproved': isApproved,
    };
  }

  // Create UserModel from Firestore Map
  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      name: map['name'] ?? '',
      email: map['email'] ?? '',
      phone: map['phone'] ?? '',
      isApproved: map['isApproved'] ?? false,
    );
  }
}