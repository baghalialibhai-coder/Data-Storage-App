import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class CloudinaryService {
  final String cloudName = "dhik3djqj";
  final String uploadPreset = "flutter_upload";

  /// ---------------- SINGLE FILE UPLOAD ----------------
  Future<String?> uploadFile(File file) async {
    try {
      final uri = Uri.parse(
        "https://api.cloudinary.com/v1_1/$cloudName/auto/upload",
      );

      final request = http.MultipartRequest('POST', uri)
        ..fields['upload_preset'] = uploadPreset
        ..files.add(await http.MultipartFile.fromPath('file', file.path));

      final response = await request.send();

      if (response.statusCode == 200) {
        final res = await http.Response.fromStream(response);
        final data = json.decode(res.body);

        return data['secure_url'];
      } else {
      //  print("❌ Upload failed: ${response.statusCode}");
        return null;
      }
    } catch (e) {
     // print("❌ Error: $e");
      return null;
    }
  }

  /// ---------------- MULTIPLE IMAGE UPLOAD ----------------
  Future<List<String>> uploadImages(List<File> images) async {
    List<String> urls = [];

    for (File image in images) {
      String? url = await uploadFile(image);
      if (url != null) {
        urls.add(url);
      }
    }

    return urls;
  }

  /// ---------------- AUDIO UPLOAD ----------------
  Future<String?> uploadAudio(File audioFile) async {
    return await uploadFile(audioFile);
  }

  /// ---------------- COMBINED UPLOAD ----------------
  Future<Map<String, dynamic>> uploadMedia({
    required List<File> imageFiles,
    File? audioFile,
  }) async {
    try {
      // Upload images
      List<String> imageUrls = await uploadImages(imageFiles);

      // Upload audio (optional)
      String? audioUrl;
      if (audioFile != null) {
        audioUrl = await uploadAudio(audioFile);
      }

      return {
        "imageUrls": imageUrls,
        "audioUrl": audioUrl,
      };
    } catch (e) {
     // print("❌ Combined upload error: $e");
      return {
        "imageUrls": [],
        "audioUrl": null,
      };
    }
  }
}