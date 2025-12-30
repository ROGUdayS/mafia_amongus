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
  int _mafiaCount = 1;
  bool _hasDetective = false;
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('GOD CONFIGURATION', style: TextStyle(color: Color(0xFFFFD700), fontWeight: FontWeight.bold)),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Color(0xFFFFD700)),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'GAME SETTINGS',
              style: TextStyle(color: Colors.white, fontSize: 20, letterSpacing: 1.5, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 30),
            
            // Mafia Count Selection
            const Text('Number of Mafias', style: TextStyle(color: Colors.grey, fontSize: 16)),
            const SizedBox(height: 10),
            Row(
              children: [
                _buildOptionBtn('1', _mafiaCount == 1, () => setState(() => _mafiaCount = 1)),
                const SizedBox(width: 20),
                _buildOptionBtn('2', _mafiaCount == 2, () => setState(() => _mafiaCount = 2)),
              ],
            ),

            const SizedBox(height: 30),

            // Detective Toggle
            const Text('Include Detective?', style: TextStyle(color: Colors.grey, fontSize: 16)),
            const SizedBox(height: 10),
            Row(
              children: [
                _buildOptionBtn('YES', _hasDetective, () => setState(() => _hasDetective = true)),
                const SizedBox(width: 20),
                _buildOptionBtn('NO', !_hasDetective, () => setState(() => _hasDetective = false)),
              ],
            ),

            const Spacer(),

            // Create Session Button
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFB71C1C),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _isLoading ? null : _createSession,
                child: _isLoading 
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text('CREATE SESSION', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionBtn(String label, bool isSelected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFD700) : Colors.grey[900],
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isSelected ? const Color(0xFFFFD700) : Colors.grey[700]!, width: 2),
          boxShadow: isSelected ? [BoxShadow(color: const Color(0xFFFFD700).withOpacity(0.4), blurRadius: 10)] : [],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.black : Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
    );
  }

  Future<void> _createSession() async {
    setState(() => _isLoading = true);

    try {
      // Generate Room Code (6 chars)
      const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
      final rnd = Random();
      String roomCode = String.fromCharCodes(Iterable.generate(
          6, (_) => chars.codeUnitAt(rnd.nextInt(chars.length))));

      // Create Session in Realtime Database
      final roomRef = FirebaseDatabase.instance.ref('sessions/$roomCode');
      
      await roomRef.set({
        'createdAt': ServerValue.timestamp,
        'mafiaCount': _mafiaCount,
        'hasDetective': _hasDetective,
        'status': 'waiting',
      });

      // Add Host
      // Using push() allows us to add the host as a player with a unique ID
      await roomRef.child('players').push().set({
        'name': 'God', 
        'role': 'host', 
        'isAlive': true
      });

      if (!mounted) return;

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => LobbyScreen(
            isHost: true,
            roomCode: roomCode,
            mafiaCount: _mafiaCount,
            hasDetective: _hasDetective,
          ),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error creating session: $e')),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}
