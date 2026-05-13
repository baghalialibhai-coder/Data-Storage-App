import '../models/ProductModel.dart';
import 'OfflineService.dart';
import 'FirebaseService.dart';
import 'CloudinaryService.dart';
import 'dart:io';
import 'dart:async';

class SyncService {
  final OfflineService _offline = OfflineService();
  final FirebaseService _firebase = FirebaseService();
  final CloudinaryService _cloudinary = CloudinaryService();

  static Timer? _syncTimer;
  static Timer? _autoSyncDebounceTimer;
  static bool _isSyncing = false;

  // Start periodic sync every 30 seconds
  static void startPeriodicSync({Duration interval = const Duration(seconds: 30)}) {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(interval, (timer) async {
      if (!_isSyncing) {
        await SyncService().syncAll();
      }
    });
  }

  static void stopPeriodicSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  // Trigger auto-sync after user action
  static void triggerAutoSync() {
    _autoSyncDebounceTimer?.cancel();
    _autoSyncDebounceTimer = Timer(const Duration(seconds: 1), () async {
      if (!_isSyncing) {
        print("🔄 Auto-sync triggered");
        await SyncService().syncAll();
      }
    });
  }

  // Main sync method - handles both directions
  Future<void> syncAll() async {
    if (_isSyncing) {
      print("⚠️ Sync already in progress, skipping...");
      return;
    }

    _isSyncing = true;

    try {
      print("🔄 Starting sync...");

      // 1. Push local changes to Firebase
      await pushLocalChangesToFirebase();

      // 2. Pull remote changes to local
      await pullFirebaseChangesToLocal();

      print("✅ Sync completed successfully");
    } catch (e) {
      print("❌ Sync error: $e");
    } finally {
      _isSyncing = false;
    }
  }

  // Push local unsynced changes to Firebase
  Future<void> pushLocalChangesToFirebase() async {
    final unsynced = _offline.getUnsyncedProducts();
    print("📤 Pushing ${unsynced.length} unsynced items to Firebase");

    for (var entry in unsynced) {
      final localId = entry.key;
      final productMap = entry.value;

      try {
        // Check if this is a delete operation
        if (productMap['isDeleted'] == true && productMap['id'] != null) {
          await _firebase.deleteProduct(productMap['id']);
          await _offline.removeAfterDeleteSync(localId);
          print("🗑️ Deleted product from Firebase: ${productMap['id']}");
          continue;
        }

        ProductModel product = ProductModel.fromHiveMap(productMap, localId);

        // Upload media if needed
        List<String> finalImageUrls = [];
        String? finalAudioUrl;

        // Upload new images
        if (product.imageUrls != null && product.imageUrls!.isNotEmpty) {
          for (String path in product.imageUrls!) {
            if (path.startsWith('/') && File(path).existsSync()) {
              print("📤 Uploading image: $path");
              String? url = await _cloudinary.uploadFile(File(path));
              if (url != null) {
                finalImageUrls.add(url);
                print("✅ Image uploaded: $url");
              }
            } else if (path.startsWith('http')) {
              finalImageUrls.add(path);
            }
          }
        }

        // Upload new audio
        if (product.audioUrl != null &&
            product.audioUrl!.startsWith('/') &&
            File(product.audioUrl!).existsSync()) {
          print("📤 Uploading audio: ${product.audioUrl}");
          finalAudioUrl = await _cloudinary.uploadFile(File(product.audioUrl!));
          if (finalAudioUrl != null) {
            print("✅ Audio uploaded: $finalAudioUrl");
          }
        } else if (product.audioUrl != null && product.audioUrl!.startsWith('http')) {
          finalAudioUrl = product.audioUrl;
        }

        ProductModel updatedProduct = ProductModel(
          id: product.id,
          name: product.name,
          email: product.email,
          email1: product.email1,
          phone: product.phone,
          description: product.description,
          imageUrls: finalImageUrls.isNotEmpty ? finalImageUrls : product.imageUrls,
          audioUrl: finalAudioUrl ?? product.audioUrl,
          isSynced: true,
          isDeleted: false,
          isUpdated: false,
        );

        if (product.id != null && product.id!.isNotEmpty) {
          await _firebase.updateProduct(updatedProduct);
          print("📝 Updated product in Firebase: ${product.id}");
        } else {
          final newId = await _firebase.addProduct(updatedProduct);
          updatedProduct.id = newId;
          print("➕ Added new product to Firebase: $newId");
        }

        await _offline.markAsSynced(localId);

        if (product.id == null && updatedProduct.id != null) {
          final updatedMap = updatedProduct.toHiveMap();
          updatedMap['isSynced'] = true;
          updatedMap['id'] = updatedProduct.id;
          await OfflineService.box.putAt(localId, updatedMap);
        }

      } catch (e) {
        print("❌ Failed to sync product at index $localId: $e");
      }
    }
  }

  // Pull Firebase changes to local - COMPLETELY FIXED VERSION
  Future<void> pullFirebaseChangesToLocal() async {
    try {
      // Get all products from Firebase
      final remoteProducts = await _firebase.getProducts();
      print("📥 Pulling ${remoteProducts.length} products from Firebase");

      if (remoteProducts.isEmpty) {
        print("⚠️ No products found in Firebase");
        return;
      }

      // Get all local products
      List<ProductModel> localProducts = [];
      try {
        localProducts = _offline.getAllProducts();
        print("📦 Local products count: ${localProducts.length}");
      } catch (e) {
        print("Error getting local products: $e");
        localProducts = [];
      }

      // Process each remote product
      for (var remoteProduct in remoteProducts) {
        try {
          if (remoteProduct.name.isEmpty) {
            print("⚠️ Skipping product with empty name");
            continue;
          }

          // Check if product exists locally
          ProductModel? localProduct;

          // Try to find by Firebase ID first
          if (remoteProduct.id != null && remoteProduct.id!.isNotEmpty) {
            localProduct = _offline.getProductById(remoteProduct.id!);
          }

          // If not found, try to find by name and phone
          if (localProduct == null) {
            for (var p in localProducts) {
              if (p.name == remoteProduct.name && p.phone == remoteProduct.phone) {
                localProduct = p;
                break;
              }
            }
          }

          if (localProduct == null) {
            // New product - save locally
            print("➕ New product from Firebase: ${remoteProduct.name}");
            await _saveRemoteProductToLocal(remoteProduct);
          } else {
            // Existing product - update if needed
            final shouldUpdate = _shouldUpdateLocal(localProduct, remoteProduct);

            if (shouldUpdate && localProduct.isSynced) {
              print("📝 Updating local product: ${remoteProduct.name}");
              await _updateLocalProduct(remoteProduct, localProduct.localId!);
            } else if (!localProduct.isSynced) {
              print("⚠️ Skipping update - local has unsynced changes: ${remoteProduct.name}");
            }
          }
        } catch (e) {
          print("❌ Error processing product ${remoteProduct.name}: $e");
          continue;
        }
      }

      print("✅ Pull completed successfully");
    } catch (e, stackTrace) {
      print("❌ Error pulling from Firebase: $e");
      print("Stack trace: $stackTrace");
    }
  }

  // Force full sync (clears and reloads all from Firebase)
  Future<void> forceFullSync() async {
    if (_isSyncing) {
      print("⚠️ Sync already in progress");
      return;
    }

    _isSyncing = true;

    try {
      print("🔄 Starting force full sync...");

      // Get all products from Firebase
      final remoteProducts = await _firebase.getProducts();
      print("📥 Got ${remoteProducts.length} products from Firebase");

      // Clear all local products
      await _offline.clearAll();
      print("🗑️ Cleared local products");

      // Save all Firebase products locally
      for (var product in remoteProducts) {
        await _saveRemoteProductToLocal(product);
      }

      print("✅ Force full sync completed. ${remoteProducts.length} products synced");
    } catch (e) {
      print("❌ Force full sync error: $e");
    } finally {
      _isSyncing = false;
    }
  }

  // Save remote product to local storage
  Future<void> _saveRemoteProductToLocal(ProductModel product) async {
    try {
      final productMap = product.toHiveMap();
      productMap['isSynced'] = true;
      productMap['isUpdated'] = false;
      productMap['isDeleted'] = false;
      await OfflineService.box.add(productMap);
      print("💾 Saved to local: ${product.name}");
    } catch (e) {
      print("❌ Error saving product to local: $e");
    }
  }

  // Update local product with remote data
  Future<void> _updateLocalProduct(ProductModel remoteProduct, int localId) async {
    try {
      final productMap = remoteProduct.toHiveMap();
      productMap['isSynced'] = true;
      productMap['isUpdated'] = false;
      productMap['isDeleted'] = false;
      await OfflineService.box.putAt(localId, productMap);
      print("💾 Updated local: ${remoteProduct.name}");
    } catch (e) {
      print("❌ Error updating local product: $e");
    }
  }

  // Check if local product should be updated
  bool _shouldUpdateLocal(ProductModel local, ProductModel remote) {
    if (!local.isSynced) return false;
    if (local.updatedAt == null && remote.updatedAt != null) return true;
    if (local.updatedAt != null && remote.updatedAt == null) return false;
    if (local.updatedAt == null && remote.updatedAt == null) return false;
    return remote.updatedAt!.isAfter(local.updatedAt!);
  }

  // Manual sync with progress callback
  Future<void> syncWithProgress({
    Function(String status)? onProgress,
    Function(bool success, String message)? onComplete,
  }) async {
    try {
      if (onProgress != null) onProgress("Pushing local changes...");
      await pushLocalChangesToFirebase();

      if (onProgress != null) onProgress("Pulling remote changes...");
      await pullFirebaseChangesToLocal();

      if (onComplete != null) onComplete(true, "Sync completed successfully");
    } catch (e) {
      if (onComplete != null) onComplete(false, "Sync failed: $e");
    }
  }
}