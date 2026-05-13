import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/ProductModel.dart';
import '../models/UserModel.dart';

class FirebaseService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // ---------------- USER ----------------
  Future<void> addUser(UserModel user) async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) throw Exception("User not logged in");

    await _firestore.collection('users').doc(userId).set({
      ...user.toMap(),
      'isApproved': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<UserModel?> getUser(String userId) async {
    final doc = await _firestore.collection('users').doc(userId).get();
    if (!doc.exists) return null;
    return UserModel.fromMap(doc.data()!);
  }

  Future<void> updateUser(UserModel user) async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) throw Exception("User not logged in");

    await _firestore.collection('users').doc(userId).update(user.toMap());
  }

  Future<void> deleteUser() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) throw Exception("User not logged in");

    await _firestore.collection('users').doc(userId).delete();
  }

  // ---------------- PRODUCT ----------------

  /// Add Product - returns the document ID
  Future<String> addProduct(ProductModel product) async {
    final userEmail = FirebaseAuth.instance.currentUser?.email;
    if (userEmail == null) throw Exception("User not logged in");

    final docRef = await _firestore.collection('products').add({
      ...product.toFirestoreMap(),
      'email': userEmail,
      'createdAt': FieldValue.serverTimestamp(),
    });

    return docRef.id;
  }

  /// Get All Products of Current User
  Future<List<ProductModel>> getProducts() async {
    final userEmail = FirebaseAuth.instance.currentUser?.email;
    if (userEmail == null) return [];

    final snapshot = await _firestore
        .collection('products')
        .where('email', isEqualTo: userEmail)
        .where('isDeleted', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .get();

    return snapshot.docs.map((doc) {
      return ProductModel.fromFirestore(doc.data(), doc.id);
    }).toList();
  }

  /// Update Product
  Future<void> updateProduct(ProductModel product) async {
    if (product.id == null || product.id!.isEmpty) {
      throw Exception("Product ID is required for update");
    }

    try {
      final userEmail = FirebaseAuth.instance.currentUser?.email;
      if (userEmail == null) throw Exception("User not logged in");

      // Prepare update data
      final updateData = {
        ...product.toFirestoreMap(),
        'email': userEmail, // Ensure email is preserved
        'updatedAt': FieldValue.serverTimestamp(),
        'isSynced': true,
        'isUpdated': false,
      };

      // Remove fields that shouldn't be updated
      updateData.remove('createdAt'); // Don't overwrite creation time
      updateData.remove('id'); // Don't update the ID field

      // Update in Firestore
      await _firestore
          .collection('products')
          .doc(product.id)
          .update(updateData);

      print("✅ Product updated successfully in Firebase: ${product.id}");
    } catch (e) {
      print("❌ Error updating product in Firebase: $e");
      rethrow;
    }
  }

  /// Delete Product (soft delete)
  Future<void> deleteProduct(String docId) async {
    await _firestore.collection('products').doc(docId).update({
      'isDeleted': true,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Permanently delete product
  Future<void> permanentlyDeleteProduct(String docId) async {
    await _firestore.collection('products').doc(docId).delete();
  }
}