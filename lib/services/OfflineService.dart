import 'package:hive/hive.dart';
import '../models/ProductModel.dart';

class OfflineService {
  static const String boxName = "productsBox";
  static Box? _box;

  // Initialize Hive box
  static Future<void> init() async {
    _box = await Hive.openBox(boxName);
  }

  static Box get box {
    if (_box == null) {
      throw Exception("Hive box not initialized. Call OfflineService.init() first.");
    }
    return _box!;
  }

  OfflineService();

  // Save product locally (for new products) - prevents duplicates
  Future<void> saveProduct(ProductModel product) async {
    final box = OfflineService.box;

    // Check if product with same name and phone already exists
    final existingIndex = _findProductByUniqueKey(product.name, product.phone);
    if (existingIndex != -1) {
      // Update existing instead of adding duplicate
      await updateProduct(product);
      return;
    }

    final productMap = product.toHiveMap();
    productMap['isSynced'] = false;
    productMap['isUpdated'] = false;
    productMap['isDeleted'] = false;

    final localId = await box.add(productMap);
    product.localId = localId;
  }

  // Update existing product
  Future<void> updateProduct(ProductModel product) async {
    final box = OfflineService.box;
    if (product.localId != null) {
      // Update by local ID
      if (box.containsKey(product.localId!)) {
        final existingMap = Map<String, dynamic>.from(box.getAt(product.localId!));
        existingMap.addAll(product.toHiveMap());
        existingMap['isSynced'] = false;
        existingMap['isUpdated'] = true;
        await box.putAt(product.localId!, existingMap);
      } else {
        await saveProduct(product);
      }
    } else if (product.id != null && product.id!.isNotEmpty) {
      // Find by Firebase ID
      final index = _findProductIndexById(product.id!);
      if (index != -1) {
        final existingMap = Map<String, dynamic>.from(box.getAt(index));
        existingMap.addAll(product.toHiveMap());
        existingMap['isSynced'] = false;
        existingMap['isUpdated'] = true;
        await box.putAt(index, existingMap);
        product.localId = index;
      } else {
        await saveProduct(product);
      }
    } else {
      // Find by name and phone combination
      final index = _findProductByUniqueKey(product.name, product.phone);
      if (index != -1) {
        final existingMap = Map<String, dynamic>.from(box.getAt(index));
        existingMap.addAll(product.toHiveMap());
        existingMap['isSynced'] = false;
        existingMap['isUpdated'] = true;
        await box.putAt(index, existingMap);
        product.localId = index;
      } else {
        await saveProduct(product);
      }
    }
  }

// Force delete product by multiple criteria
  Future<void> forceDeleteProduct(String? productId, String name, String phone) async {
    final box = OfflineService.box;
    List<int> indicesToDelete = [];

    // Find all matching products
    for (int i = 0; i < box.length; i++) {
      final map = Map<String, dynamic>.from(box.getAt(i));

      // Match by ID or by name+phone
      if ((productId != null && map['id'] == productId) ||
          (map['name'] == name && map['phone'] == phone)) {
        indicesToDelete.add(i);
        print("Found matching product at index $i: ${map['name']}");
      }
    }

    // Delete from end to start to maintain indices
    for (int i = indicesToDelete.length - 1; i >= 0; i--) {
      await box.deleteAt(indicesToDelete[i]);
      print("Force deleted at index ${indicesToDelete[i]}");
    }
  }
  // Clear pending sync entries for a product
  Future<void> clearPendingSyncForProduct(String? productId) async {
    if (productId == null) return;

    final box = OfflineService.box;
    for (int i = 0; i < box.length; i++) {
      final map = Map<String, dynamic>.from(box.getAt(i));
      if (map['id'] == productId) {
        // Mark as synced to prevent re-upload
        map['isSynced'] = true;
        map['isDeleted'] = true;
        await box.putAt(i, map);
        print("Cleared pending sync for product: $productId");
        break;
      }
    }
  }
  // Delete product locally
// Override deleteProductLocally to be more aggressive
  Future<void> deleteProductLocally(String? productId, {int? localId}) async {
    final box = OfflineService.box;

    try {
      // Delete by localId
      if (localId != null && box.containsKey(localId)) {
        await box.deleteAt(localId);
        print("✅ Deleted from local by localId: $localId");
        return;
      }

      // Delete by productId
      if (productId != null && productId.isNotEmpty) {
        final index = _findProductIndexById(productId);
        if (index != -1) {
          await box.deleteAt(index);
          print("✅ Deleted from local by productId: $productId");
          return;
        }
      }

      // If we get here, try to find and delete by any means
      for (int i = 0; i < box.length; i++) {
        final map = Map<String, dynamic>.from(box.getAt(i));
        if ((productId != null && map['id'] == productId) ||
            (localId != null && i == localId)) {
          await box.deleteAt(i);
          print("✅ Force deleted at index $i");
          return;
        }
      }

      print("⚠️ Product not found locally for deletion");
    } catch (e) {
      print("❌ Error deleting from local: $e");
    }
  }

  // Mark product as deleted (soft delete for sync)
  Future<void> markAsDeleted(String productId) async {
    final box = OfflineService.box;
    final index = _findProductIndexById(productId);

    if (index != -1) {
      final productMap = Map<String, dynamic>.from(box.getAt(index));
      productMap['isDeleted'] = true;
      productMap['isSynced'] = false;
      await box.putAt(index, productMap);
    }
  }

  // Get all products (no duplicates)
  List<ProductModel> getAllProducts() {
    final box = OfflineService.box;
    final List<ProductModel> products = [];
    final Set<String> uniqueKeys = {};

    for (int i = 0; i < box.length; i++) {
      final map = Map<String, dynamic>.from(box.getAt(i));
      // Filter out deleted products
      if (map['isDeleted'] != true) {
        final product = ProductModel.fromHiveMap(map, i);
        // Create unique key to prevent duplicates in UI
        final uniqueKey = "${product.name}_${product.phone}";
        if (!uniqueKeys.contains(uniqueKey)) {
          uniqueKeys.add(uniqueKey);
          products.add(product);
        }
      }
    }

    return products;
  }

  // Get only unsynced products (including updates and deletes)
  List<MapEntry<int, Map<String, dynamic>>> getUnsyncedProducts() {
    final box = OfflineService.box;
    final unsynced = <MapEntry<int, Map<String, dynamic>>>[];

    for (int i = 0; i < box.length; i++) {
      final map = Map<String, dynamic>.from(box.getAt(i));
      if (map['isSynced'] == false) {
        unsynced.add(MapEntry(i, map));
      }
    }

    return unsynced;
  }

  // Mark product as synced
  Future<void> markAsSynced(int localId) async {
    final box = OfflineService.box;
    if (box.containsKey(localId)) {
      final map = Map<String, dynamic>.from(box.getAt(localId));
      map['isSynced'] = true;
      map['isUpdated'] = false;
      await box.putAt(localId, map);
    }
  }

  // Remove product after successful delete sync
  Future<void> removeAfterDeleteSync(int localId) async {
    final box = OfflineService.box;
    if (box.containsKey(localId)) {
      await box.deleteAt(localId);
    }
  }

  // Find product index by Firebase ID
  int _findProductIndexById(String id) {
    if (id.isEmpty) return -1;

    final box = OfflineService.box;
    for (int i = 0; i < box.length; i++) {
      final map = Map<String, dynamic>.from(box.getAt(i));
      if (map['id'] == id) {
        return i;
      }
    }
    return -1;
  }

  // Find product index by unique key (name + phone)
  int _findProductByUniqueKey(String name, String phone) {
    final box = OfflineService.box;
    for (int i = 0; i < box.length; i++) {
      final map = Map<String, dynamic>.from(box.getAt(i));
      if (map['name'] == name && map['phone'] == phone && map['isDeleted'] != true) {
        return i;
      }
    }
    return -1;
  }

  // Get product by ID
// Get product by ID - FIXED
  ProductModel? getProductById(String id) {
    if (id.isEmpty) return null;

    try {
      final box = OfflineService.box;
      for (int i = 0; i < box.length; i++) {
        final map = Map<String, dynamic>.from(box.getAt(i));
        if (map['id'] == id && map['isDeleted'] != true) {
          return ProductModel.fromHiveMap(map, i);
        }
      }
    } catch (e) {
      print("Error getting product by ID: $e");
    }
    return null;
  }

  // Get product count
  int getProductCount() {
    final box = OfflineService.box;
    int count = 0;
    for (int i = 0; i < box.length; i++) {
      final map = Map<String, dynamic>.from(box.getAt(i));
      if (map['isDeleted'] != true) {
        count++;
      }
    }
    return count;
  }

  // Clear all products (for logout)
  Future<void> clearAll() async {
    final box = OfflineService.box;
    await box.clear();
  }

  // Fix duplicates (utility method)
  Future<int> fixDuplicates() async {
    final box = OfflineService.box;
    final Map<String, int> uniqueMap = {};
    final List<int> toDelete = [];

    for (int i = 0; i < box.length; i++) {
      final map = Map<String, dynamic>.from(box.getAt(i));
      if (map['isDeleted'] != true) {
        final key = "${map['name']}_${map['phone']}";
        if (uniqueMap.containsKey(key)) {
          toDelete.add(i);
        } else {
          uniqueMap[key] = i;
        }
      }
    }

    // Delete duplicates (from end to start to maintain indices)
    for (int i = toDelete.length - 1; i >= 0; i--) {
      await box.deleteAt(toDelete[i]);
    }

    return toDelete.length;
  }
}