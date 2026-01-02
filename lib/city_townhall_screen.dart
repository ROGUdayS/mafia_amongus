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

  // Mafia State
  bool _isMafiaVoting = false;
  String? _myVote;
  String? _partnerVote; // For 2nd Mafia

  // Healer State
  bool _isHealerVoting = false;
  String? _myHealerVote;

  // Detective State
  bool _isDetectiveVoting = false;
  String? _myDetectiveVote;
  bool? _investigationResult; // true = Green (Mafia), false = Red (Not Mafia)

  List<Map<String, dynamic>> _alivePlayers = [];

  @override
  void initState() {
    super.initState();
    _fetchRole();

    _listenForRoleReveal();
    _listenForGameReset();
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _listenForGameReset() {
    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/status')
        .onValue
        .listen((event) {
          if (!mounted) return;
          if (event.snapshot.value == 'waiting') {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (context) => LobbyScreen(
                  isHost: false,
                  roomCode: widget.roomCode,
                  playerName: null,
                ),
              ),
            );
          }
        });
  }

  void _listenForMafiaVotes() {
    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/mafia_votes')
        .onValue
        .listen((event) {
          if (!mounted || _role != 'MAFIA') return;

          if (event.snapshot.exists) {
            final votes = event.snapshot.value as Map;
            String? myVote;
            String? otherVote;

            votes.forEach((key, value) {
              if (key == widget.playerKey) {
                myVote = value.toString();
              } else {
                otherVote = value.toString();
              }
            });

            setState(() {
              _myVote = myVote;
              _partnerVote = otherVote;
            });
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
          _processNarration(text);
        });
  }

  void _processNarration(String text) {
    final role = _role.trim().toUpperCase();
    final lowerText = text.toLowerCase();
    debugPrint(
      'Processing Narration: "$text" | Role: "$role" | lowerText: "$lowerText"',
    );

    // 1. Role Reveal Trigger
    if (lowerText.contains("your role is now shown")) {
      if (!_showRole) setState(() => _showRole = true);
    } else {
      if (_showRole) setState(() => _showRole = false);
    }

    // 2. Mafia Voting Trigger
    if (role == 'MAFIA' && lowerText.contains("mafia, wake up")) {
      debugPrint(
        'Mafia Wake Up Condition MET. Current Voting State: $_isMafiaVoting',
      );
      if (!_isMafiaVoting) {
        _fetchAlivePlayers(excludeMafia: true);
        setState(() => _isMafiaVoting = true);
      }
    } else {
      // Only hide if we were voting and text changed significantly
      if (_isMafiaVoting && !lowerText.contains("mafia, wake up")) {
        debugPrint('Mafia Voting Hiding... (Text different)');
        setState(() => _isMafiaVoting = false);
      }
    }

    // 3. Healer Voting Trigger
    if (role == 'DOCTOR' && lowerText.contains("healer, wake up")) {
      debugPrint('Healer Wake Up Condition MET.');
      if (!_isHealerVoting) {
        _fetchAlivePlayers(excludeMafia: false);
        setState(() => _isHealerVoting = true);
      }
    } else {
      if (_isHealerVoting && !lowerText.contains("healer, wake up")) {
        setState(() => _isHealerVoting = false);
      }
    }

    // 4. Detective Voting Trigger
    if (role == 'DETECTIVE' && lowerText.contains("detective, wake up")) {
      debugPrint('Detective Wake Up Condition MET.');
      if (!_isDetectiveVoting) {
        _fetchAlivePlayers(excludeMafia: false);
        setState(() => _isDetectiveVoting = true);
      }
    } else {
      if (_isDetectiveVoting && !lowerText.contains("detective, wake up")) {
        setState(() {
          _isDetectiveVoting = false;
          _myDetectiveVote = null;
          _investigationResult = null;
        });
      }
    }
  }

  Future<void> _fetchRole() async {
    try {
      final snapshot = await FirebaseDatabase.instance
          .ref('sessions/${widget.roomCode}/players/${widget.playerKey}')
          .get();

      if (snapshot.exists) {
        final data = snapshot.value as Map;
        setState(() {
          _role = data['role']?.toString().trim().toUpperCase() ?? 'VILLAGER';
        });
        debugPrint('Role Fetched: $_role');

        // RE-CHECK Narration with the new Role
        final narrationSnap = await FirebaseDatabase.instance
            .ref('sessions/${widget.roomCode}/narration')
            .get();
        if (narrationSnap.exists) {
          _processNarration(narrationSnap.value.toString());
        }

        if (_role == 'MAFIA') {
          _listenForMafiaVotes();
        }
      }
    } catch (e) {
      debugPrint('Error fetching role: $e');
    }
  }

  Future<void> _fetchAlivePlayers({required bool excludeMafia}) async {
    debugPrint('Fetching Alive Players (Exclude Mafia: $excludeMafia)...');
    final snapshot = await FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/players')
        .get();

    if (snapshot.exists) {
      final data = snapshot.value as Map;
      final List<Map<String, dynamic>> temp = [];
      data.forEach((key, value) {
        if (value is Map) {
          final role = value['role']?.toString().toUpperCase() ?? '';
          final isAlive = value['isAlive'] ?? true;

          if (isAlive == true) {
            bool shouldAdd = true;

            // Allow actions on Self?
            // Mafia can't kill Mafia.
            if (excludeMafia && role == 'MAFIA') {
              shouldAdd = false;
            }

            // No one can target the HOST (God)
            if (role == 'HOST') {
              shouldAdd = false;
            }

            if (shouldAdd) {
              temp.add({'key': key, 'name': value['name']});
            }
          }
        }
      });

      debugPrint('Alive Players Found: ${temp.length}');
      setState(() {
        _alivePlayers = temp;
      });
    } else {
      debugPrint('No players found in snapshot.');
    }
  }

  void _castVote(String targetKey) {
    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/mafia_votes/${widget.playerKey}')
        .set(targetKey);
  }

  void _submitKill() {
    if (_myVote == null) return;

    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/night_actions/mafia_kill')
        .set(_myVote);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Kill submitted. Go back to sleep.')),
    );
    setState(() => _isMafiaVoting = false);
  }

  void _submitSave(String targetKey) {
    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/night_actions/doctor_save')
        .set(targetKey);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Save submitted. Go back to sleep.')),
    );
    setState(() => _isHealerVoting = false);
  }

  Future<void> _submitInvestigation(String targetKey) async {
    // Fetch the role of the target
    final snapshot = await FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/players/$targetKey/role')
        .get();

    bool isMafia = false;
    if (snapshot.exists) {
      final role = snapshot.value.toString().toUpperCase();
      isMafia = (role == 'MAFIA');
    }

    setState(() {
      _investigationResult = isMafia;
      _myDetectiveVote = targetKey;
    });

    // Signal God that check is done
    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/night_actions/detective_check')
        .set(true);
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
            ] else if (_isMafiaVoting) ...[
              const Text(
                "CHOOSE A VICTIM",
                style: TextStyle(
                  color: Colors.red,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              if (_partnerVote != null)
                Text(
                  "Partner voted: ${_partnerVote == _myVote ? "(AGREED)" : "(Different)"}",
                  style: const TextStyle(color: Colors.grey),
                ),
              const SizedBox(height: 20),
              Expanded(
                child: ListView.builder(
                  itemCount: _alivePlayers.length,
                  itemBuilder: (context, index) {
                    final p = _alivePlayers[index];
                    final isSelected = _myVote == p['key'];

                    return Card(
                      color: isSelected ? Colors.red : Colors.grey[900],
                      child: ListTile(
                        title: Text(
                          p['name'].toString(),
                          style: const TextStyle(color: Colors.white),
                        ),
                        leading: const Icon(Icons.person, color: Colors.white),
                        trailing: isSelected
                            ? const Icon(Icons.check, color: Colors.white)
                            : null,
                        onTap: () => _castVote(p['key']),
                      ),
                    );
                  },
                ),
              ),
              if (_myVote != null)
                Builder(
                  builder: (context) {
                    bool canSubmit = false;
                    if (_partnerVote != null) {
                      canSubmit = _partnerVote == _myVote;
                    } else {
                      canSubmit = true;
                    }

                    return ElevatedButton(
                      onPressed: canSubmit ? _submitKill : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                      ),
                      child: const Text(
                        "SUBMIT KILL",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    );
                  },
                ),
            ] else if (_isHealerVoting) ...[
              const Text(
                "CHOOSE SOMEONE TO SAVE",
                style: TextStyle(
                  color: Colors.green,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Expanded(
                child: ListView.builder(
                  itemCount: _alivePlayers.length,
                  itemBuilder: (context, index) {
                    final p = _alivePlayers[index];
                    final isSelected = _myHealerVote == p['key'];
                    return Card(
                      color: isSelected ? Colors.green : Colors.grey[900],
                      child: ListTile(
                        title: Text(
                          p['name'].toString(),
                          style: const TextStyle(color: Colors.white),
                        ),
                        leading: const Icon(
                          Icons.favorite,
                          color: Colors.white,
                        ),
                        trailing: isSelected
                            ? const Icon(Icons.check, color: Colors.white)
                            : null,
                        onTap: () {
                          setState(() => _myHealerVote = p['key']);
                        },
                      ),
                    );
                  },
                ),
              ),
              if (_myHealerVote != null)
                ElevatedButton(
                  onPressed: () => _submitSave(_myHealerVote!),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                  ),
                  child: const Text(
                    "SAVE PERSON",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
            ] else if (_isDetectiveVoting) ...[
              const Text(
                "CHOOSE SUSPECT TO INVESTIGATE",
                style: TextStyle(
                  color: Colors.blue,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),

              if (_investigationResult != null) ...[
                // Result Phase
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(30),
                          decoration: BoxDecoration(
                            color: _investigationResult!
                                ? Colors.green
                                : Colors.red,
                            shape: BoxShape.circle,
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.white24,
                                blurRadius: 20,
                                spreadRadius: 5,
                              ),
                            ],
                          ),
                          child: Icon(
                            _investigationResult! ? Icons.check : Icons.close,
                            size: 80,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          _investigationResult! ? "IS MAFIA" : "NOT MAFIA",
                          style: TextStyle(
                            color: _investigationResult!
                                ? Colors.green
                                : Colors.red,
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                // Selection Phase
                Expanded(
                  child: ListView.builder(
                    itemCount: _alivePlayers.length,
                    itemBuilder: (context, index) {
                      final p = _alivePlayers[index];
                      // final isSelected = _myDetectiveVote == p['key'];
                      return Card(
                        color: Colors
                            .grey[900], // isSelected ? Colors.blue : Colors.grey[900],
                        child: ListTile(
                          title: Text(
                            p['name'].toString(),
                            style: const TextStyle(color: Colors.white),
                          ),
                          leading: const Icon(Icons.search, color: Colors.blue),
                          onTap: () => _submitInvestigation(p['key']),
                        ),
                      );
                    },
                  ),
                ),
              ],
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
