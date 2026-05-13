import 'dart:io';
import '../models/ProductModel.dart';
import 'CloudinaryService.dart';
import 'FirebaseService.dart';

class ProductUploadService {
  final CloudinaryService _cloudinary = CloudinaryService();
  final FirebaseService _firebase = FirebaseService();

  Future<void> uploadProductWithMedia({
    required ProductModel product,
    required List<File> imageFiles,
    File? audioFile,
  }) async {
    try {
      // ---------------- Upload Images ----------------
      List<String> imageUrls = [];

      for (File image in imageFiles) {
        String? url = await _cloudinary.uploadFile(image);
        if (url != null) {
          imageUrls.add(url);
        }
      }

      // ---------------- Upload Audio ----------------
      String? audioUrl;
      if (audioFile != null) {
        audioUrl = await _cloudinary.uploadFile(audioFile);
      }

      // ---------------- Assign to Product ----------------
      product.imageUrls = imageUrls;
      product.audioUrl = audioUrl;

      // ---------------- Save in Firebase ----------------
      await _firebase.addProduct(product);

     // print("✅ Product uploaded successfully");
    } catch (e) {
     // print("❌ Upload failed: $e");
      throw Exception("Upload failed");
    }
  }
}