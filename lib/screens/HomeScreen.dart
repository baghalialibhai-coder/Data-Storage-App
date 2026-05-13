import 'package:datakeeper/screens/profileScreen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/ProductModel.dart';
import '../services/FirebaseService.dart';
import '../screens/product_screen.dart';
import '../services/SyncService.dart';
import '../services/OfflineService.dart';
import '../services/AuthService.dart';
import 'ProductDetailScreen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'LoginScreen.dart';
import 'package:flutter/services.dart';
import 'dart:math' as math;
import 'dart:async';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  List<ProductModel> products = [];
  bool isLoading = true;
  bool isSyncing = false;
  Timer? _autoSyncTimer;

  // Add these to prevent UI fluctuations
  bool _isAutoSyncing = false;
  List<ProductModel> _cachedProducts = [];

  late AnimationController _floatController;
  late AnimationController _shimmerController;
  late AnimationController _listController;

  final OfflineService _offlineService = OfflineService();
  final SyncService _syncService = SyncService();
  final AuthService _authService = AuthService();
  final FirebaseService _firebaseService = FirebaseService();

  @override
  void initState() {
    super.initState();

    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);

    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    _listController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    loadProducts();
    fixExistingDuplicates();

    // Start auto-sync
    _startAutoSync();

    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));
  }

  @override
  void dispose() {
    _floatController.dispose();
    _shimmerController.dispose();
    _listController.dispose();
    _stopAutoSync();
    super.dispose();
  }

  void _startAutoSync() {
    _stopAutoSync();
    _autoSyncTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      _performAutoSync();
    });
  }

  void _stopAutoSync() {
    _autoSyncTimer?.cancel();
    _autoSyncTimer = null;
  }

  // Smooth auto-sync without UI fluctuations
  Future<void> _performAutoSync() async {
    // Don't sync if already syncing or if widget is not mounted
    if (isSyncing || _isAutoSyncing || !mounted) return;

    // Only sync if user is logged in
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _isAutoSyncing = true;

    try {
      // Cache current products before sync
      _cachedProducts = List.from(products);

      // Perform sync in background without showing loading state
      await _syncService.syncAll();

      // Get updated products silently
      final updatedProducts = _offlineService.getAllProducts();

      // Check if there are actual changes
      if (!_areProductsEqual(products, updatedProducts) && mounted) {
        // Update products without triggering rebuild animation
        setState(() {
          products = updatedProducts;
        });

        // Silent update - no snackbar
        if (kDebugMode) {
          print("Auto-sync completed at ${DateTime.now()} - ${products.length} products");
        }
      }
    } catch (e) {
      // Silent fail for auto-sync
      if (kDebugMode) {
        print("Auto-sync error: $e");
      }
    } finally {
      _isAutoSyncing = false;
      if (mounted) {
        // Ensure we don't show syncing indicator for auto-sync
        if (isSyncing) {
          setState(() => isSyncing = false);
        }
      }
    }
  }

  // Helper method to compare product lists without triggering unnecessary rebuilds
  bool _areProductsEqual(List<ProductModel> oldList, List<ProductModel> newList) {
    if (oldList.length != newList.length) return false;

    for (int i = 0; i < oldList.length; i++) {
      if (oldList[i].id != newList[i].id ||
          oldList[i].name != newList[i].name ||
          oldList[i].phone != newList[i].phone ||
          oldList[i].email != newList[i].email ||
          oldList[i].email1 != newList[i].email1 ||
          oldList[i].description != newList[i].description) {
        return false;
      }
    }
    return true;
  }

  void showSafeSnackBar(String message, {Color backgroundColor = Colors.green}) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                backgroundColor == Colors.green
                    ? Icons.check_circle_outline
                    : backgroundColor == Colors.red
                    ? Icons.error_outline
                    : Icons.info_outline,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(message, style: const TextStyle(fontWeight: FontWeight.w500))),
            ],
          ),
          backgroundColor: backgroundColor,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      );
    }
  }

  Future<void> forceFullSync() async {
    if (isSyncing || _isAutoSyncing) return;
    setState(() => isSyncing = true);
    try {
      showSafeSnackBar("Starting force sync...", backgroundColor: Colors.blue);
      await _syncService.forceFullSync();
      await loadProducts();
      showSafeSnackBar(
        "Force sync completed! ${products.length} products loaded",
        backgroundColor: Colors.green,
      );
    } catch (e) {
      showSafeSnackBar("Force sync failed: $e", backgroundColor: Colors.red);
    } finally {
      if (mounted) setState(() => isSyncing = false);
    }
  }

  Future<void> fixExistingDuplicates() async {
    final fixed = await _offlineService.fixDuplicates();
    if (fixed > 0) {
      print("Fixed $fixed duplicate products");
      await loadProducts();
      if (mounted) {
        showSafeSnackBar("Fixed $fixed duplicate products", backgroundColor: Colors.green);
      }
    }
  }

  Future<void> loadProducts() async {
    if (!mounted) return;
    setState(() => isLoading = true);
    products = _offlineService.getAllProducts();
    if (mounted) {
      setState(() => isLoading = false);
      _listController.forward(from: 0);
    }
  }

  Future<void> syncNow() async {
    if (isSyncing || _isAutoSyncing) return;
    setState(() => isSyncing = true);
    try {
      await _syncService.syncAll();
      await loadProducts();
      showSafeSnackBar("Synced Successfully ✅", backgroundColor: Colors.green);
    } catch (e) {
      print("Sync error: $e");
      showSafeSnackBar(
        "Sync failed: ${e.toString().substring(0, 100)}",
        backgroundColor: Colors.red,
      );
    } finally {
      if (mounted) setState(() => isSyncing = false);
    }
  }

  void addProduct() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductScreen(
          product: ProductModel(
            name: '',
            phone: '',
            description: '',
            email: '',
            email1: '',
          ),
        ),
      ),
    ).then((_) {
      if (mounted) loadProducts();
    });
  }

  void _showOptions(ProductModel product) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Text(
                  product.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2D2D2D),
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.delete_outline_rounded, color: Colors.red.shade400),
                ),
                title: const Text(
                  "Delete",
                  style: TextStyle(fontWeight: FontWeight.w600, color: Colors.red),
                ),
                subtitle: Text("Remove permanently", style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                onTap: () async {
                  Navigator.pop(bottomSheetContext);
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      title: const Text("Delete Product"),
                      content: Text("Are you sure you want to delete ${product.name}?"),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text("Cancel"),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(context, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text("Delete", style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  );
                  if (confirm != true) return;
                  if (mounted) setState(() => isLoading = true);
                  try {
                    if (product.id != null && product.id!.isNotEmpty) {
                      await _firebaseService.permanentlyDeleteProduct(product.id!);
                    }
                    if (product.localId != null) {
                      await _offlineService.deleteProductLocally(product.id, localId: product.localId);
                    }
                    await _offlineService.deleteProductLocally(product.id);
                    await _offlineService.forceDeleteProduct(product.id, product.name, product.phone);
                    await _offlineService.clearPendingSyncForProduct(product.id);
                    await loadProducts();
                    await _syncService.syncAll();
                    await loadProducts();
                    if (mounted) {
                      showSafeSnackBar(
                        "Product deleted successfully ✅",
                        backgroundColor: Colors.green,
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      showSafeSnackBar("Error deleting product: $e", backgroundColor: Colors.red);
                    }
                  } finally {
                    if (mounted) setState(() => isLoading = false);
                  }
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.edit, color: Colors.green),
                ),
                title: Text("Edit", style: TextStyle(fontWeight: FontWeight.w600, color: Colors.green.shade700)),
                onTap: () => Navigator.pop(bottomSheetContext),
              ),
              SizedBox(
                height: 5,),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.close_rounded, color: Colors.grey.shade600),
                ),
                title: Text("Cancel", style: TextStyle(fontWeight: FontWeight.w600, color: Colors.grey.shade700)),
                onTap: () => Navigator.pop(bottomSheetContext),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  Future<void> _signOut() async {
    // Stop auto-sync when signing out
    _stopAutoSync();

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Container(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.red.shade300, Colors.red.shade500],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.red.withOpacity(0.3),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.logout_rounded, size: 36, color: Colors.white),
                ),
                const SizedBox(height: 20),
                const Text(
                  "Sign Out?",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  "Are you sure you want to sign out?",
                  style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          // Restart auto-sync if cancelled
                          _startAutoSync();
                          Navigator.pop(context);
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text("Cancel"),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          Navigator.pop(context);
                          await _authService.logout(context);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        child: const Text("Sign Out", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF667eea), Color(0xFF764ba2)],
          ),
        ),
        child: Stack(
          children: [
            _buildDecorativeOrbs(),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    child: FutureBuilder<User?>(
                      future: Future.value(FirebaseAuth.instance.currentUser),
                      builder: (context, snapshot) {
                        String email = snapshot.data?.email ?? "User";
                        String name = email.split('@')[0];

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "Hello, 👋",
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Colors.white.withOpacity(0.8),
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    Text(
                                      name.toUpperCase(),
                                      style: const TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        letterSpacing: 1.2,
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    _buildHeaderButton(
                                      icon: Icons.person_outline_rounded,
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(builder: (_) => const ProfileScreen()),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _buildHeaderButton(
                                      icon: Icons.logout_rounded,
                                      onTap: _signOut,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: Colors.white.withOpacity(0.3)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.inventory_2_outlined, color: Colors.white, size: 15),
                                      const SizedBox(width: 6),
                                      Text(
                                        "${products.length} Products",
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Spacer(),
                                // Only show manual sync button - auto-sync runs in background
                                Tooltip(
                                  message: "Tap: Manual Sync | Long press: Force full sync",
                                  child: GestureDetector(
                                    onTap: isSyncing || _isAutoSyncing ? null : syncNow,
                                    onLongPress: forceFullSync,
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 300),
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                      decoration: BoxDecoration(
                                        color: (isSyncing || _isAutoSyncing)
                                            ? Colors.white.withOpacity(0.35)
                                            : Colors.white.withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: Colors.white.withOpacity(0.4)),
                                      ),
                                      child: Row(
                                        children: [
                                          (isSyncing || _isAutoSyncing)
                                              ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                              : const Icon(Icons.sync_rounded, color: Colors.white, size: 15),
                                          const SizedBox(width: 6),
                                          Text(
                                            (isSyncing || _isAutoSyncing) ? "Syncing..." : "Sync",
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  Expanded(
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Color(0xFFF5F4FA),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(32),
                          topRight: Radius.circular(32),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(32),
                          topRight: Radius.circular(32),
                        ),
                        child: isLoading
                            ? _buildLoadingState()
                            : products.isEmpty
                            ? _buildEmptyState()
                            : _buildProductList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: _buildFAB(),
    );
  }

  Widget _buildDecorativeOrbs() {
    return AnimatedBuilder(
      animation: _floatController,
      builder: (_, __) {
        final offset = math.sin(_floatController.value * math.pi * 2) * 12;
        return Stack(
          children: [
            Positioned(
              top: -40 + offset,
              right: -30,
              child: _glowOrb(120, const Color(0xFF9C6FE4).withOpacity(0.35)),
            ),
            Positioned(
              top: 100 - offset * 0.5,
              left: -50,
              child: _glowOrb(160, const Color(0xFF667eea).withOpacity(0.25)),
            ),
            Positioned(
              top: 60 + offset * 0.7,
              right: 80,
              child: _glowOrb(60, Colors.white.withOpacity(0.12)),
            ),
          ],
        );
      },
    );
  }

  Widget _glowOrb(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: [BoxShadow(color: color, blurRadius: 40, spreadRadius: 10)],
      ),
    );
  }

  Widget _buildHeaderButton({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(0.3)),
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF667eea).withOpacity(0.2),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: const CircularProgressIndicator(
              color: Color(0xFF667eea),
              strokeWidth: 3,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            "Loading products...",
            style: TextStyle(color: Colors.grey.shade500, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF667eea).withOpacity(0.1),
                  const Color(0xFF764ba2).withOpacity(0.1),
                ],
              ),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.inventory_2_outlined,
              size: 64,
              color: Color(0xFF667eea),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            "No Products Yet",
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF2D2D2D),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Tap the + button to add your first product",
            style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 32),
          GestureDetector(
            onTap: addProduct,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF667eea), Color(0xFF764ba2)],
                ),
                borderRadius: BorderRadius.circular(30),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF667eea).withOpacity(0.4),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Text(
                    "Add Product",
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductList() {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 100),
      itemCount: products.length,
      itemBuilder: (_, index) {
        final product = products[index];
        final delay = index * 0.08;
        return AnimatedBuilder(
          animation: _listController,
          builder: (_, child) {
            final t = (_listController.value - delay).clamp(0.0, 1.0);
            final curve = Curves.easeOutCubic.transform(t);
            return Transform.translate(
              offset: Offset(0, 30 * (1 - curve)),
              child: Opacity(opacity: curve, child: child),
            );
          },
          child: GestureDetector(
            onLongPress: () => _showOptions(product),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ProductDetailScreen(product: product),
                ),
              ).then((_) {
                if (mounted) loadProducts();
              });
            },
            child: _buildProductCard(product, index),
          ),
        );
      },
    );
  }

  Widget _buildProductCard(ProductModel product, int index) {
    final List<List<Color>> gradients = [
      [const Color(0xFF667eea), const Color(0xFF764ba2)],
      [const Color(0xFFf093fb), const Color(0xFFf5576c)],
      [const Color(0xFF4facfe), const Color(0xFF00f2fe)],
      [const Color(0xFF43e97b), const Color(0xFF38f9d7)],
      [const Color(0xFFfa709a), const Color(0xFFfee140)],
    ];
    final gradient = gradients[index % gradients.length];

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: gradient[0].withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: gradient[0],
                width: 4,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: gradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: gradient[0].withOpacity(0.4),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(Icons.inventory_2_rounded, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.person_outline_rounded, size: 16, color: Color(0xFF667eea)),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            product.name,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1A1A2E),
                              letterSpacing: 0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    if ((product.email1 ?? product.email ?? "").isNotEmpty)
                      Row(
                        children: [
                          Icon(Icons.email_outlined, size: 14, color: Colors.grey.shade500),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              product.email1 ?? product.email ?? "",
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade600,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    if ((product.email1 ?? product.email ?? "").isNotEmpty) const SizedBox(height: 4),
                    if (product.description.isNotEmpty)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.notes_rounded, size: 14, color: Colors.grey.shade400),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              product.description,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade500,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0EEFF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF667eea)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFAB() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF667eea), Color(0xFF764ba2)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF667eea).withOpacity(0.5),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: FloatingActionButton(
        onPressed: addProduct,
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: const Icon(Icons.add_rounded,color: Colors.white, size: 28),
      ),
    );
  }
}