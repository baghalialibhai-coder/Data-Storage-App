import 'package:cloud_firestore/cloud_firestore.dart';

class ProductModel {
  String? id;
  String name;
  String? email;
  String? email1;
  String phone;
  String description;
  List<String>? imageUrls;
  String? audioUrl;
  bool isDeleted;
  bool isUpdated;
  bool isSynced;
  int? localId; // For Hive indexing
  DateTime? createdAt;
  DateTime? updatedAt;

  ProductModel({
    this.id,
    required this.name,
    this.email,
    this.email1,
    required this.phone,
    required this.description,
    this.imageUrls,
    this.audioUrl,
    this.isSynced = false,
    this.isDeleted = false,
    this.isUpdated = false,
    this.localId,
    this.createdAt,
    this.updatedAt,
  });

  // Convert ProductModel to Map for Firebase
  Map<String, dynamic> toFirestoreMap() {
    return {
      'name': name,
      'email': email,
      'email1': email1,
      'phone': phone,
      'description': description,
      'imageUrls': imageUrls ?? [],
      'audioUrl': audioUrl ?? '',
      'isDeleted': isDeleted,
      'isUpdated': isUpdated,
      'createdAt': createdAt ?? FieldValue.serverTimestamp(),
      'updatedAt': updatedAt ?? FieldValue.serverTimestamp(),
    };
  }

  // Convert Map (from Firebase) to ProductModel
  factory ProductModel.fromFirestore(Map<String, dynamic> map, String docId) {
    return ProductModel(
      id: docId,
      name: map['name'] ?? '',
      email: map['email'],
      email1: map['email1'],
      phone: map['phone'] ?? '',
      description: map['description'] ?? '',
      imageUrls: map['imageUrls'] != null
          ? List<String>.from(map['imageUrls'])
          : [],
      audioUrl: map['audioUrl'] ?? '',
      isSynced: true, // Already in Firebase
      isDeleted: map['isDeleted'] ?? false,
      isUpdated: false,
      createdAt: map['createdAt'] != null ? (map['createdAt'] as Timestamp).toDate() : null,
      updatedAt: map['updatedAt'] != null ? (map['updatedAt'] as Timestamp).toDate() : null,
    );
  }

  // Convert to Map for Hive storage
  Map<String, dynamic> toHiveMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'email1': email1,
      'phone': phone,
      'description': description,
      'imageUrls': imageUrls ?? [],
      'audioUrl': audioUrl ?? '',
      'isSynced': isSynced,
      'isDeleted': isDeleted,
      'isUpdated': isUpdated,
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  // Convert from Hive Map to ProductModel
  factory ProductModel.fromHiveMap(Map<String, dynamic> map, int localId) {
    return ProductModel(
      id: map['id'],
      name: map['name'] ?? '',
      email: map['email'],
      email1: map['email1'],
      phone: map['phone'] ?? '',
      description: map['description'] ?? '',
      imageUrls: map['imageUrls'] != null
          ? List<String>.from(map['imageUrls'])
          : [],
      audioUrl: map['audioUrl'] ?? '',
      isSynced: map['isSynced'] ?? false,
      isDeleted: map['isDeleted'] ?? false,
      isUpdated: map['isUpdated'] ?? false,
      localId: localId,
      createdAt: map['createdAt'] != null ? DateTime.parse(map['createdAt']) : null,
      updatedAt: map['updatedAt'] != null ? DateTime.parse(map['updatedAt']) : null,
    );
  }

  // Create a copy of the product with updated fields
  ProductModel copyWith({
    String? id,
    String? name,
    String? email,
    String? email1,
    String? phone,
    String? description,
    List<String>? imageUrls,
    String? audioUrl,
    bool? isSynced,
    bool? isDeleted,
    bool? isUpdated,
    int? localId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ProductModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      email1: email1 ?? this.email1,
      phone: phone ?? this.phone,
      description: description ?? this.description,
      imageUrls: imageUrls ?? this.imageUrls,
      audioUrl: audioUrl ?? this.audioUrl,
      isSynced: isSynced ?? this.isSynced,
      isDeleted: isDeleted ?? this.isDeleted,
      isUpdated: isUpdated ?? this.isUpdated,
      localId: localId ?? this.localId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // Equality operators to prevent duplicates
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ProductModel &&
        other.id == id &&
        other.name == name &&
        other.phone == phone;
  }

  @override
  int get hashCode => id.hashCode ^ name.hashCode ^ phone.hashCode;

  @override
  String toString() {
    return 'ProductModel(id: $id, name: $name, phone: $phone, description: $description, isSynced: $isSynced)';
  }
}