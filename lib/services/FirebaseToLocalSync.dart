import '../services/FirebaseService.dart';
import '../services/OfflineService.dart';

class FirebaseToLocalSync {
  final FirebaseService _firebaseService = FirebaseService();
  final OfflineService _offlineService = OfflineService();

  Future<void> syncFirebaseToLocal() async {
    final remoteProducts = await _firebaseService.getProducts();

    for (var product in remoteProducts) {
      await _offlineService.saveProduct(product);
    }
  }
}