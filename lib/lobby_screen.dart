import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_database/firebase_database.dart';
import 'dart:math';
import 'god_game_screen.dart';

class LobbyScreen extends StatefulWidget {
  final bool isHost;
  final int mafiaCount;
  final bool hasDetective;
  final String? roomCode;
  final String? playerName;

  const LobbyScreen({
    super.key,
    required this.isHost,
    this.mafiaCount = 1,
    this.hasDetective = false,
    this.roomCode,
    this.playerName,
  });

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  late String _currentRoomCode;
  bool _isLoading = true;
  int _mafiaCount = 1;
  bool _hasDetective = false;
  DatabaseReference? _myPlayerRef;

  @override
  void initState() {
    super.initState();
    _currentRoomCode = widget.roomCode ?? 'ERROR';
    _mafiaCount = widget.mafiaCount;
    _hasDetective = widget.hasDetective;

    if (!widget.isHost) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _joinRoom();
      });
    } else {
      _isLoading = false;
      _saveSession();
      _findHostRef();
    }
  }

  Future<void> _saveSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('session_room_code', _currentRoomCode);
    await prefs.setString('session_role', widget.isHost ? 'host' : 'citizen');
    if (widget.playerName != null) {
      prefs.setString('session_player_name', widget.playerName!);
    }
    if (_myPlayerRef != null && _myPlayerRef!.key != null) {
      await prefs.setString('session_player_key', _myPlayerRef!.key!);
    }
  }

  Future<void> _clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('session_room_code');
    await prefs.remove('session_role');
    await prefs.remove('session_player_name');
    await prefs.remove('session_player_key');
  }

  Future<void> _findHostRef() async {
    try {
      final roomRef = FirebaseDatabase.instance.ref(
        'sessions/$_currentRoomCode',
      );
      final snapshot = await roomRef.child('players').get();

      if (snapshot.exists) {
        final players = snapshot.children;
        for (final player in players) {
          final playerData = player.value as Map;
          if (playerData['role'] == 'host') {
            _myPlayerRef = player.ref;

            // IF HOST DISCONNECTS WHILE IN LOBBY, DELETE SESSION
            FirebaseDatabase.instance
                .ref('sessions/$_currentRoomCode')
                .onDisconnect()
                .remove();

            _saveSession();
            break;
          }
        }
      }
    } catch (e) {
      debugPrint('Error finding host ref: $e');
    }
  }

  Future<void> _joinRoom() async {
    try {
      final roomRef = FirebaseDatabase.instance.ref(
        'sessions/$_currentRoomCode',
      );
      final event = await roomRef.once();

      if (!event.snapshot.exists) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Room not found!')));
        Navigator.pop(context);
        return;
      }

      // Check if we already have a session key to rejoin
      final prefs = await SharedPreferences.getInstance();
      final savedKey = prefs.getString('session_player_key');

      if (savedKey != null) {
        final existingPlayerRef = roomRef.child('players/$savedKey');
        final playerSnapshot = await existingPlayerRef.get();
        if (playerSnapshot.exists) {
          // Rejoin successful
          _myPlayerRef = existingPlayerRef;
          if (mounted) {
            setState(() => _isLoading = false);
          }
          _saveSession(); // Refresh session expiry if we had any (none here, but good practice)
          return;
        }
      }

      // Add player to the RTDB
      final playerName =
          widget.playerName ?? 'Player ${Random().nextInt(1000)}';

      final newPlayerRef = roomRef.child('players').push();
      _myPlayerRef = newPlayerRef;

      await newPlayerRef.set({
        'name': playerName,
        'role': 'citizen',
        'isAlive': true,
      });

      if (mounted) {
        _saveSession();
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error joining: $e')));
        Navigator.pop(context);
      }
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _onLeave() {
    _clearSession();
    if (widget.isHost) {
      // If Host leaves, delete the entire session
      FirebaseDatabase.instance.ref('sessions/$_currentRoomCode').remove();
    } else {
      // If Player leaves, just remove themselves
      _myPlayerRef?.remove();
    }
  }

  Future<void> _updateSettings() async {
    if (!widget.isHost) return;
    try {
      await FirebaseDatabase.instance.ref('sessions/$_currentRoomCode').update({
        'mafiaCount': _mafiaCount,
        'hasDetective': _hasDetective,
      });
    } catch (e) {
      debugPrint('Error updating settings: $e');
    }
  }

  void _startGame(BuildContext context) async {
    // 1. Update Game Status in Firebase
    try {
      // PREVENT SESSION DELETION ON DISCONNECT NOW THAT GAME IS STARTING
      await FirebaseDatabase.instance
          .ref('sessions/$_currentRoomCode')
          .onDisconnect()
          .cancel();

      await FirebaseDatabase.instance.ref('sessions/$_currentRoomCode').update({
        'status': 'playing',
      });
    } catch (e) {
      debugPrint('Error starting game: $e');
    }

    // 2. Navigate to God Game Screen
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => GodGameScreen(
            mafiaCount: _mafiaCount,
            hasDetective: _hasDetective,
            roomCode: _currentRoomCode,
          ),
        ),
      );
    }
  }

  Widget _buildOptionBtn(String label, bool isSelected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFD700) : Colors.grey[900],
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? const Color(0xFFFFD700) : Colors.grey[700]!,
            width: 2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.black : Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeColor = widget.isHost
        ? const Color(0xFFFFD700)
        : const Color(0xFFC0C0C0);

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _onLeave();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          title: Text(
            widget.isHost ? 'GOD LOBBY' : 'CITY LOBBY',
            style: TextStyle(color: themeColor, fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.black,
          iconTheme: IconThemeData(color: themeColor),
        ),
        body: _isLoading
            ? Center(child: CircularProgressIndicator(color: themeColor))
            : Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        children: [
                          // Room Code Display
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.grey[900],
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(color: themeColor, width: 2),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  'INVITE CODE',
                                  style: TextStyle(
                                    color: Colors.grey[400],
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SelectableText(
                                      _currentRoomCode,
                                      style: TextStyle(
                                        color: themeColor,
                                        fontSize: 36,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 8,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    IconButton(
                                      icon: Icon(Icons.copy, color: themeColor),
                                      onPressed: () {
                                        Clipboard.setData(
                                          ClipboardData(text: _currentRoomCode),
                                        );
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text('Room code copied!'),
                                          ),
                                        );
                                      },
                                      tooltip: 'Copy Code',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 30),

                          // HOST CONTROLS (Settings)
                          if (widget.isHost) ...[
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'GAME SETTINGS',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                            const SizedBox(height: 15),
                            Container(
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                color: Colors.grey[850],
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'Mafias:',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                        ),
                                      ),
                                      Row(
                                        children: [
                                          _buildOptionBtn(
                                            '1',
                                            _mafiaCount == 1,
                                            () {
                                              setState(() => _mafiaCount = 1);
                                              _updateSettings();
                                            },
                                          ),
                                          const SizedBox(width: 10),
                                          _buildOptionBtn(
                                            '2',
                                            _mafiaCount == 2,
                                            () {
                                              setState(() => _mafiaCount = 2);
                                              _updateSettings();
                                            },
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 15),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'Detective:',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                        ),
                                      ),
                                      Row(
                                        children: [
                                          _buildOptionBtn(
                                            'YES',
                                            _hasDetective,
                                            () {
                                              setState(
                                                () => _hasDetective = true,
                                              );
                                              _updateSettings();
                                            },
                                          ),
                                          const SizedBox(width: 10),
                                          _buildOptionBtn(
                                            'NO',
                                            !_hasDetective,
                                            () {
                                              setState(
                                                () => _hasDetective = false,
                                              );
                                              _updateSettings();
                                            },
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 30),
                          ],

                          // Players List
                          // ... (rest of the build method)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: StreamBuilder<DatabaseEvent>(
                              stream: FirebaseDatabase.instance
                                  .ref('sessions/$_currentRoomCode')
                                  .onValue,
                              builder: (context, snapshot) {
                                if (snapshot.hasError) {
                                  return Text(
                                    'Error: ${snapshot.error}',
                                    style: const TextStyle(color: Colors.red),
                                  );
                                }

                                if (snapshot.connectionState ==
                                    ConnectionState.waiting) {
                                  return const Text(
                                    'Loading players...',
                                    style: TextStyle(color: Colors.white),
                                  );
                                }

                                // Check if room was deleted (value is null)
                                if (!snapshot.hasData ||
                                    snapshot.data!.snapshot.value == null) {
                                  if (!widget.isHost) {
                                    // Schedule forced exit for players
                                    WidgetsBinding.instance.addPostFrameCallback(
                                      (_) {
                                        if (mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Host has disbanded the lobby.',
                                              ),
                                            ),
                                          );
                                          Navigator.of(context).pop();
                                        }
                                      },
                                    );
                                    return const Center(
                                      child: Text(
                                        'Disbanding...',
                                        style: TextStyle(color: Colors.white),
                                      ),
                                    );
                                  }
                                  return const Text(
                                    'Waiting for players...',
                                    style: TextStyle(color: Colors.grey),
                                  );
                                }

                                // Parse Data
                                final data =
                                    snapshot.data!.snapshot.value
                                        as Map<dynamic, dynamic>;
                                final playersMap =
                                    data['players'] as Map<dynamic, dynamic>? ??
                                    {};

                                final players = playersMap.values
                                    .map(
                                      (e) =>
                                          Map<String, dynamic>.from(e as Map),
                                    )
                                    .toList();

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'CONNECTED PLAYERS (${players.length})',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      height: 300, // Fixed height for list
                                      child: ListView.builder(
                                        itemCount: players.length,
                                        itemBuilder: (context, index) {
                                          final player = players[index];
                                          return Container(
                                            margin: const EdgeInsets.only(
                                              bottom: 10,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 20,
                                              vertical: 15,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.grey[850],
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  player['role'] == 'host'
                                                      ? Icons.star
                                                      : Icons.person,
                                                  color:
                                                      player['role'] == 'host'
                                                      ? const Color(0xFFFFD700)
                                                      : Colors.white,
                                                ),
                                                const SizedBox(width: 15),
                                                Text(
                                                  player['name'] ?? 'Unknown',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                          const SizedBox(
                            height: 20,
                          ), // Add some spacing at the end of scroll content
                        ],
                      ),
                    ),
                  ),

                  // Start Game Button (Host Only) - Fixed at bottom
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: widget.isHost
                          ? SizedBox(
                              width: double.infinity,
                              height: 55,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFB71C1C),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: () {
                                  _startGame(context);
                                },
                                child: const Text(
                                  'START GAME',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            )
                          : const Center(
                              child: Text(
                                'Waiting for God to start the game...',
                                style: TextStyle(
                                  color: Colors.grey,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
