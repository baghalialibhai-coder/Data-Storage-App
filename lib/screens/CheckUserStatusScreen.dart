import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:datakeeper/screens/pendingScreen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'HomeScreen.dart';

class CheckUserStatusScreen extends StatelessWidget {
  const CheckUserStatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = FirebaseAuth.instance.currentUser?.uid;

    if (userId == null) {
      return const Scaffold(
        body: Center(child: Text("User not logged in")),
      );
    }

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final data = snapshot.data!.data() as Map<String, dynamic>;

        bool isApproved = data['isApproved'] ?? false;

        if (isApproved) {
          return const HomeScreen(); // ✅ Approved
        } else {
          return const PendingScreen(); // ❌ Not Approved
        }
      },
    );
  }
}