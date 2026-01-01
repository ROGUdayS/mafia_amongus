import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lobby_screen.dart';
import 'god_game_screen.dart';
import 'role_selection_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    // Artificial delay for splash effect
    await Future.delayed(const Duration(seconds: 4));

    if (!mounted) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final roomCode = prefs.getString('session_room_code');
      // Default to citizen if not found, but usually should be present if roomCode is
      final role = prefs.getString('session_role') ?? 'citizen';
      final playerName = prefs.getString('session_player_name');

      if (roomCode != null && roomCode.isNotEmpty) {
        // Verify if session still exists in Firebase
        final snapshot = await FirebaseDatabase.instance
            .ref('sessions/$roomCode')
            .get();

        if (snapshot.exists && snapshot.value != null) {
          final data = snapshot.value as Map;
          final status = data['status'] ?? 'waiting';
          final int mafiaCount = data['mafiaCount'] is int
              ? data['mafiaCount']
              : 1;
          final bool hasDetective = data['hasDetective'] == true;

          if (!mounted) return;

          if (role == 'host') {
            if (status == 'playing') {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (context) => GodGameScreen(
                    mafiaCount: mafiaCount,
                    hasDetective: hasDetective,
                    roomCode: roomCode,
                  ),
                ),
              );
            } else {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (context) => LobbyScreen(
                    isHost: true,
                    roomCode: roomCode,
                    mafiaCount: mafiaCount,
                    hasDetective: hasDetective,
                  ),
                ),
              );
            }
            return;
          } else {
            // Citizen - always go to Lobby (Lobby handles status? Actually Lobby just shows "Waiting for God".
            // If the game is already playing, the citizen might need to go to a GameScreen?
            // BUT for now, the requirement was mainly about keeping the session alive.
            // The user hasn't asked for a "Citizen Game Screen" yet.
            // So Lobby is the correct place for now.)
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (context) => LobbyScreen(
                  isHost: false,
                  roomCode: roomCode,
                  playerName: playerName,
                  mafiaCount: mafiaCount, // Optional for citizen
                  hasDetective: hasDetective, // Optional for citizen
                ),
              ),
            );
            return;
          }
        } else {
          // Session expired or deleted
          await prefs.clear();
        }
      }
    } catch (e) {
      debugPrint('Error checking session: $e');
    }

    if (!mounted) return;

    // Default fall-through: Go to Role Selection
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (context) => const RoleSelectionScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor:
          Colors.black, // Mafia theme usually works well with dark mode
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background Logo
          Center(
            child: Opacity(
              opacity: 0.3, // Subtle background
              child: Image.asset('assets/images/logo.png', fit: BoxFit.contain),
            ),
          ),
          // Lottie Animation
          Center(
            child: Lottie.asset(
              'assets/animations/mafia.json',
              width: 300,
              height: 300,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) {
                debugPrint('Lottie Error: $error');
                return Center(
                  child: Text(
                    'Failed to load animation:\n$error',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
