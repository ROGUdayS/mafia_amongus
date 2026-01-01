import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'dart:math';
import 'lobby_screen.dart';

class GodSetupScreen extends StatefulWidget {
  const GodSetupScreen({super.key});

  @override
  State<GodSetupScreen> createState() => _GodSetupScreenState();
}

class _GodSetupScreenState extends State<GodSetupScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
        _createSession();
    });
  }

  Future<void> _createSession() async {
    try {
      // Generate Room Code (6 chars)
      const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
      final rnd = Random();
      String roomCode = String.fromCharCodes(Iterable.generate(
          6, (_) => chars.codeUnitAt(rnd.nextInt(chars.length))));

      // Create Session in Realtime Database with defaults
      final roomRef = FirebaseDatabase.instance.ref('sessions/$roomCode');
      
      await roomRef.set({
        'createdAt': ServerValue.timestamp,
        'mafiaCount': 1, // Default
        'hasDetective': false, // Default
        'status': 'waiting',
      });

      // Add Host
      await roomRef.child('players').push().set({
        'name': 'God', 
        'role': 'host', 
        'isAlive': true
      });

      if (!mounted) return;

      // Replace navigation stack so Back doesn't return to the 'Loading' screen
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => LobbyScreen(
            isHost: true,
            roomCode: roomCode,
            mafiaCount: 1,
            hasDetective: false,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error creating session: $e')),
      );
      Navigator.pop(context); // Go back if error
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Color(0xFFFFD700)),
            SizedBox(height: 20),
            Text('Creating Universe...', style: TextStyle(color: Color(0xFFFFD700), fontSize: 18)),
          ],
        ),
      ),
    );
  }
}
