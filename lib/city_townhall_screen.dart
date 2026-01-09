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
          } else {
            setState(() {
              _myVote = null;
              _partnerVote = null;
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

  // Cache Alive Status
  bool _amIAlive = true;

  void _processNarration(String text) {
    // If I'm dead, I shouldn't be voting at night.
    // Exception: Day voting shows list but disables tap (handled in build).
    // For Night roles, we just don't show the UI at all.
    // Note: _amIAlive is updated in _fetchRole/init/stream.

    final role = _role.trim().toUpperCase();
    final lowerText = text.toLowerCase();
    debugPrint(
      'Processing Narration: "$text" | Role: "$role" | Alive: $_amIAlive',
    );

    // 1. Role Reveal Trigger
    if (lowerText.contains("your role is now shown")) {
      if (!_showRole) setState(() => _showRole = true);
    } else {
      if (_showRole) setState(() => _showRole = false);
    }

    // 2. Mafia Voting Trigger
    if (role == 'MAFIA' && lowerText.contains("mafia, wake up")) {
      if (_amIAlive) {
        if (!_isMafiaVoting) {
          _fetchAlivePlayers(excludeMafia: true);
          setState(() => _isMafiaVoting = true);
        }
      }
    } else {
      // Hide if text changes
      if (_isMafiaVoting && !lowerText.contains("mafia, wake up")) {
        setState(() => _isMafiaVoting = false);
      }
    }

    // 3. Healer Voting Trigger
    if (role == 'DOCTOR' && lowerText.contains("healer, wake up")) {
      if (_amIAlive) {
        if (!_isHealerVoting) {
          _fetchAlivePlayers(excludeMafia: false);
          setState(() => _isHealerVoting = true);
        }
      }
    } else {
      if (_isHealerVoting && !lowerText.contains("healer, wake up")) {
        setState(() => _isHealerVoting = false);
      }
    }

    // 4. Detective Voting Trigger
    if (role == 'DETECTIVE' &&
        lowerText.contains("detective") &&
        lowerText.contains("wake")) {
      if (_amIAlive) {
        if (!_isDetectiveVoting) {
          _fetchAlivePlayers(excludeMafia: false);
          setState(() => _isDetectiveVoting = true);
        }
      }
    } else {
      // Hide if text changes
      if (_isDetectiveVoting &&
          (!lowerText.contains("detective") || !lowerText.contains("wake"))) {
        setState(() {
          _isDetectiveVoting = false;
          _myDetectiveVote = null;
          _investigationResult = null;
        });
      }
    }

    // 5. Day Voting Trigger (Using Outcome Signals)
    // Matches: "(KILLED)" or "(SAVED)" sent by God
    if (lowerText.contains("(killed)") || lowerText.contains("(saved)")) {
      if (!_isDayVoting) {
        // Force cleanup of night modes
        setState(() {
          _isMafiaVoting = false;
          _isHealerVoting = false;
          _isDetectiveVoting = false;
          _showRole = false;
        });

        _fetchAlivePlayers(excludeMafia: false);
        _listenForDayVotes();
        setState(() => _isDayVoting = true);
      }
      // Store the narration for display logic
      _dayPhaseNarration = text;
    } else if (lowerText.contains("figure out who") ||
        lowerText.contains("uncover who")) {
      // Fallback for older legacy text or safety
      if (!_isDayVoting) {
        _fetchAlivePlayers(excludeMafia: false);
        _listenForDayVotes();
        setState(() => _isDayVoting = true);
        _dayPhaseNarration = text;
      }
    } else {
      // If we are day voting, we likely stay in day voting until phase reset?
      // God resets 'night_actions' etc at start of Loop, but text might persist?
      // "Night falls" (Start of Loop) -> Trigger to Clear Day Voting?
      if (_isDayVoting &&
          (lowerText.contains("night falls") || lowerText.contains("roles"))) {
        setState(() => _isDayVoting = false);
      }
    }
  }

  // State to hold the specific text for Day Screen
  String _dayPhaseNarration = "";

  // --- Day Voting Logic ---
  bool _isDayVoting = false;
  Map<String, dynamic> _publicVotes = {};

  void _listenForDayVotes() {
    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/day_votes')
        .onValue
        .listen((event) {
          if (!mounted) return;
          if (event.snapshot.exists) {
            setState(() {
              _publicVotes = Map<String, dynamic>.from(
                event.snapshot.value as Map,
              );
            });
          } else {
            setState(() => _publicVotes = {});
          }
        });
  }

  void _castVote(String targetKey) {
    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/mafia_votes/${widget.playerKey}')
        .set(targetKey);
  }

  // Helper to get list of names who voted for a target
  List<String> _getVotersFor(String targetKey) {
    List<String> voters = [];
    _publicVotes.forEach((voterKey, votedTarget) {
      if (votedTarget == targetKey) {
        voters.add(_getPlayerName(voterKey));
      }
    });
    return voters;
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
          _amIAlive = data['isAlive'] ?? true;
        });
        debugPrint('Role Fetched: $_role | Alive: $_amIAlive');

        // RE-CHECK Narration with the new Role and Status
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
      int mafiaCount = 0;

      data.forEach((key, value) {
        if (value is Map) {
          final role = value['role']?.toString().toUpperCase() ?? '';
          final isAlive = value['isAlive'] ?? true;

          // Sync Local Alive Status
          if (key == widget.playerKey) {
            if (_amIAlive != isAlive) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _amIAlive = isAlive);
              });
            }
          }

          if (isAlive == true) {
            if (role == 'MAFIA') mafiaCount++;
            bool shouldAdd = true;
            if (excludeMafia && role == 'MAFIA') shouldAdd = false;
            // Host is never a candidate to vote for
            if (role == 'HOST') shouldAdd = false;

            if (shouldAdd) temp.add({'key': key, 'name': value['name']});
          }
        }
      });
      setState(() {
        _alivePlayers = temp;
        _aliveMafiaCount = mafiaCount;
      });
    }
  }

  // Removed unused _isMeAlive

  void _castDayVote(String targetKey) {
    // Optimistic Feedback
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Voting...", style: TextStyle(color: Colors.white)),
        duration: Duration(milliseconds: 500),
        backgroundColor: Colors.grey,
      ),
    );

    FirebaseDatabase.instance
        .ref('sessions/${widget.roomCode}/day_votes/${widget.playerKey}')
        .set(targetKey)
        .then((_) {
          // Success
        })
        .catchError((e) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text("Vote failed: $e")));
        });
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

  int _aliveMafiaCount = 0;

  String _getPlayerName(String key) {
    if (_alivePlayers.isEmpty) return "Unknown";
    try {
      final p = _alivePlayers.firstWhere(
        (element) => element['key'] == key,
        orElse: () => {},
      );
      if (p.isNotEmpty) return p['name'].toString();
    } catch (_) {}
    return "Unknown";
  }

  Future<void> _submitInvestigation(String targetKey) async {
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
        return const Color(0xFFFFD700);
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
              // Role Reveal UI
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
            ] else if (_isDayVoting) ...[
              // DAY VOTING UI + DEATH REVEAL
              if (_dayPhaseNarration.contains("(KILLED)")) ...[
                Column(
                  children: [
                    const Icon(Icons.dangerous, size: 60, color: Colors.red),
                    Text(
                      _dayPhaseNarration
                          .replaceAll(" (KILLED)", "")
                          .toUpperCase(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.red,
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      "There was one person who didn’t make it out through the night. Now its onto the rest of you to figure out who you think the mafia is.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 16,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ] else if (_dayPhaseNarration.contains("(SAVED)")) ...[
                Column(
                  children: [
                    const Icon(Icons.shield, size: 60, color: Colors.green),
                    const Text(
                      "NO ONE DIED",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.green,
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      "The mafia made their move last night, but the healer intervened just in time. Now it’s up to the rest of you to uncover who the mafia is.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 16,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const Text(
                  "PUBLIC VOTE",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              const Divider(color: Colors.grey, height: 40),
              const Text(
                "VOTE FOR SUSPECTS",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _alivePlayers.isEmpty
                    ? const Center(
                        child: Text(
                          "Loading Candidates...",
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _alivePlayers.length,
                        itemBuilder: (context, index) {
                          final p = _alivePlayers[index];
                          final targetKey = p['key'];
                          List<String> voters = _getVotersFor(targetKey);
                          bool iVotedForThem = false;
                          if (_publicVotes.containsKey(widget.playerKey)) {
                            if (_publicVotes[widget.playerKey] == targetKey)
                              iVotedForThem = true;
                          }
                          return Card(
                            color: iVotedForThem
                                ? Colors.orange.withOpacity(0.2)
                                : Colors.grey[900],
                            shape: iVotedForThem
                                ? RoundedRectangleBorder(
                                    side: const BorderSide(
                                      color: Colors.orange,
                                      width: 2,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  )
                                : null,
                            child: Padding(
                              padding: const EdgeInsets.all(12.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ListTile(
                                    title: Text(
                                      p['name'].toString(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    trailing: Text(
                                      "${voters.length} Votes",
                                      style: const TextStyle(
                                        color: Colors.orange,
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    onTap: () {
                                      if (_amIAlive) {
                                        _castDayVote(targetKey);
                                      } else {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              "Dead players cannot vote!",
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                  if (voters.isNotEmpty) ...[
                                    const Divider(color: Colors.grey),
                                    Text(
                                      "Voted by: ${voters.join(', ')}",
                                      style: const TextStyle(
                                        color: Colors.grey,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ] else if (_isMafiaVoting) ...[
              // Mafia UI (Abbreviated for safety, assuming handled by diff block intelligently? No, I must include content)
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
                  "Partner voted for: ${_getPlayerName(_partnerVote!)}",
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
              const SizedBox(height: 20),
              Expanded(
                child: ListView.builder(
                  itemCount: _alivePlayers.length,
                  itemBuilder: (context, index) {
                    final p = _alivePlayers[index];
                    final isSelected = _myVote == p['key'];
                    final isPartnerSelection = _partnerVote == p['key'];
                    return Card(
                      color: isSelected
                          ? Colors.red
                          : (isPartnerSelection
                                ? Colors.red.withOpacity(0.3)
                                : Colors.grey[900]),
                      child: ListTile(
                        title: Text(
                          p['name'].toString(),
                          style: const TextStyle(color: Colors.white),
                        ),
                        leading: const Icon(Icons.person, color: Colors.white),
                        trailing: isSelected
                            ? const Icon(Icons.check, color: Colors.white)
                            : (isPartnerSelection
                                  ? const Icon(
                                      Icons.people,
                                      color: Colors.white54,
                                    )
                                  : null),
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
                    if (_aliveMafiaCount > 1) {
                      if (_partnerVote != null && _partnerVote == _myVote)
                        canSubmit = true;
                    } else {
                      canSubmit = true;
                    }
                    return ElevatedButton(
                      onPressed: canSubmit ? _submitKill : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: canSubmit ? Colors.red : Colors.grey,
                      ),
                      child: Text(
                        _aliveMafiaCount > 1 && !canSubmit
                            ? "WAITING FOR AGREEMENT..."
                            : "SUBMIT KILL",
                        style: const TextStyle(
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
                        onTap: () => setState(() => _myHealerVote = p['key']),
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
              Expanded(
                child: ListView.builder(
                  itemCount: _alivePlayers.length,
                  itemBuilder: (context, index) {
                    final p = _alivePlayers[index];
                    final isSelectedTarget = _myDetectiveVote == p['key'];
                    final bool showResult =
                        isSelectedTarget && _investigationResult != null;
                    return Card(
                      color: Colors.grey[900],
                      child: ListTile(
                        title: Text(
                          p['name'].toString(),
                          style: TextStyle(
                            color: (showResult
                                ? (_investigationResult == true
                                      ? Colors.green
                                      : Colors.red)
                                : Colors.white),
                            fontWeight: showResult
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                        leading: Icon(
                          showResult
                              ? (_investigationResult == true
                                    ? Icons.check_circle
                                    : Icons.cancel)
                              : Icons.search,
                          color: (showResult
                              ? (_investigationResult == true
                                    ? Colors.green
                                    : Colors.red)
                              : Colors.blue),
                        ),
                        onTap: _investigationResult == null
                            ? () => _submitInvestigation(p['key'])
                            : null,
                      ),
                    );
                  },
                ),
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

                      // Auto-recovery: If we see KILLED/SAVED but are NOT in Day Voting, force update.
                      // usage of addPostFrameCallback to avoid build-phase setState errors
                      if ((narration.contains("(KILLED)") ||
                              narration.contains("(SAVED)")) &&
                          !_isDayVoting) {
                        _dayPhaseNarration = narration;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && !_isDayVoting) {
                            debugPrint(
                              "Auto-recovering Day Voting State from Narration Stream",
                            );
                            _fetchAlivePlayers(excludeMafia: false);
                            _listenForDayVotes();
                            setState(() => _isDayVoting = true);
                          }
                        });
                      }

                      return Center(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                narration,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  height: 1.5,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                              if (narration.contains("(KILLED)") ||
                                  narration.contains("(SAVED)")) ...[
                                const SizedBox(height: 30),
                                ElevatedButton(
                                  onPressed: () {
                                    setState(() {
                                      _isDayVoting = true;
                                      _isMafiaVoting = false;
                                      _isHealerVoting = false;
                                      _isDetectiveVoting = false;
                                      _dayPhaseNarration = narration;
                                    });
                                    _fetchAlivePlayers(excludeMafia: false);
                                    _listenForDayVotes();
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.red,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 30,
                                      vertical: 15,
                                    ),
                                  ),
                                  child: const Text(
                                    "GO TO VOTE",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(
                          Icons.nightlight_round,
                          size: 80,
                          color: Colors.white54,
                        ),
                        SizedBox(height: 30),
                        Text(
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
