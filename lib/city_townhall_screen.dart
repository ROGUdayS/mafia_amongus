import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'lobby_screen.dart';

class CityTownHallScreen extends StatefulWidget {
  final String roomCode;
  final String playerKey;

  const CityTownHallScreen({
    super.key,
    required this.roomCode,
    required this.playerKey,
  });

  @override
  State<CityTownHallScreen> createState() => _CityTownHallScreenState();
}

class _CityTownHallScreenState extends State<CityTownHallScreen> {
  bool _showRole = false;
  String _role = 'Loading...';

  @override
  void initState() {
    super.initState();
    _fetchRole();

    _listenForRoleReveal();
    _listenForGameReset();
  }

  void _listenForGameReset() {
    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/status')
        .onValue
        .listen((event) {
          if (!mounted) return;
          if (event.snapshot.value == 'waiting') {
            // Game has been reset by God, go back to Lobby
            // Import LobbyScreen for navigation
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (context) => LobbyScreen(
                  isHost: false, // Player is never host here
                  roomCode: widget.roomCode,
                  playerName: null, // Will re-fetch or use session
                ),
              ),
            );
          }
        });
  }

  void _listenForRoleReveal() {
    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/narration')
        .onValue
        .listen((event) {
          if (!mounted) return;

          final text = event.snapshot.value?.toString() ?? '';

          // If the specific "Role Reveal" text is active, SHOW the role
          if (text.contains("Your role is now shown on your screens")) {
            // Only update if not already showing
            if (!_showRole) {
              setState(() {
                _showRole = true;
              });
            }
          } else {
            // If text changes to anything else, HIDE the role
            if (_showRole) {
              setState(() {
                _showRole = false;
              });
            }
          }
        });
  }

  Future<void> _fetchRole() async {
    try {
      final snapshot = await FirebaseDatabase.instance
          .ref('sessions/${widget.roomCode}/players/${widget.playerKey}')
          .get();

      if (snapshot.exists) {
        final data = snapshot.value as Map;
        setState(() {
          _role = data['role']?.toString().toUpperCase() ?? 'VILLAGER';
          _role = data['role']?.toString().toUpperCase() ?? 'VILLAGER';
        });
        // Removed _startTimer() from here, now triggered by listener
      }
    } catch (e) {
      debugPrint('Error fetching role: $e');
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  Color _getRoleColor() {
    switch (_role) {
      case 'MAFIA':
        return Colors.red;
      case 'DETECTIVE':
        return Colors.blue;
      case 'DOCTOR':
        return Colors.green;
      default:
        return const Color(0xFFFFD700); // Gold for villagers
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'CITY TOWN HALL',
          style: TextStyle(
            color: Color(0xFFC0C0C0),
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Color(0xFFC0C0C0)),
        automaticallyImplyLeading: false,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_showRole) ...[
              const Text(
                'YOUR ROLE IS',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 18,
                  letterSpacing: 2,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 500),
                child: Text(
                  _role,
                  key: ValueKey<String>(_role),
                  style: TextStyle(
                    color: _getRoleColor(),
                    fontSize: 48,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 4,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 40),
              const Text(
                'SHHH! KEEP IT SECRET!',
                style: TextStyle(
                  color: Colors.grey,
                  fontStyle: FontStyle.italic,
                ),
                textAlign: TextAlign.center,
              ),
            ] else ...[
              Expanded(
                child: StreamBuilder<DatabaseEvent>(
                  stream: FirebaseDatabase.instance
                      .ref('sessions/${widget.roomCode}/narration')
                      .onValue,
                  builder: (context, snapshot) {
                    if (snapshot.hasData &&
                        snapshot.data!.snapshot.value != null) {
                      final narration = snapshot.data!.snapshot.value
                          .toString();
                      return Center(
                        child: SingleChildScrollView(
                          child: Text(
                            narration,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              height: 1.5,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      );
                    }
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.nightlight_round,
                          size: 80,
                          color: Colors.white54,
                        ),
                        const SizedBox(height: 30),
                        const Text(
                          'WAITING FOR GOD...',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
