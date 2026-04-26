import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:audioplayers/audioplayers.dart';

void main() => runApp(const PolarityApp());

class PolarityApp extends StatelessWidget {
  const PolarityApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Polarity',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true),
        home: const GamePage(),
      );
}

// particles drift right; player sits center as charge field
// matches color = good, mismatch = bad
class Particle {
  Offset p;
  Offset v;
  bool positive; // true = red, attracted by negative; repelled by positive
  Particle(this.p, this.v, this.positive);
}

class GamePage extends StatefulWidget {
  const GamePage({super.key});
  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> with SingleTickerProviderStateMixin {
  late Ticker _ticker;
  final _sfx = AudioPlayer();
  final _rng = Random();
  final List<Particle> _parts = [];
  bool _playerPositive = true;
  Size _size = Size.zero;
  int _score = 0;
  int _lives = 3;
  int _best = 0;
  bool _dead = false;
  Duration _last = Duration.zero;
  double _spawnAcc = 0;
  Offset _player = Offset.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_size == Size.zero) {
      _size = MediaQuery.of(context).size;
      _player = Offset(_size.width * 0.5, _size.height * 0.5);
    }
  }

  void _tick(Duration t) {
    final dt = (t - _last).inMicroseconds / 1e6;
    _last = t;
    if (dt > 0.1 || _size == Size.zero || _dead) return;
    setState(() {
      // spawn
      _spawnAcc += dt;
      final spawnRate = max(0.4, 0.9 - _score * 0.01);
      while (_spawnAcc > spawnRate) {
        _spawnAcc -= spawnRate;
        final yy = _rng.nextDouble() * _size.height;
        final pos = Offset(-30, yy);
        final speed = 80 + _rng.nextDouble() * 60 + _score * 1.5;
        _parts.add(Particle(pos, Offset(speed, 0), _rng.nextBool()));
      }
      // update particles
      for (final pr in _parts) {
        // attraction/repulsion from player
        final d = _player - pr.p;
        final dist = max(20.0, d.distance);
        final like = pr.positive == _playerPositive;
        final force = like ? -1 : 1;
        final mag = 18000 / (dist * dist);
        pr.v += d / dist * (force * mag * dt);
        pr.p += pr.v * dt;
      }
      // collisions with player
      _parts.removeWhere((pr) {
        if ((pr.p - _player).distance < 36) {
          if (pr.positive == _playerPositive) {
            _dead = true;
            return true;
          } else {
            _score++;
            if (_score > _best) _best = _score;
            _sfx.play(AssetSource('sfx.wav'));
            return true;
          }
        }
        return pr.p.dx > _size.width + 60;
      });
    });
  }

  void _flip() {
    if (_dead) {
      setState(() {
        _dead = false;
        _score = 0;
        _lives = 3;
        _parts.clear();
        _spawnAcc = 0;
      });
      return;
    }
    setState(() => _playerPositive = !_playerPositive);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _sfx.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1E),
      body: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_dead) { _flip(); return; }
          // also let user move player by drag
          setState(() => _player = e.localPosition);
          _flip();
        },
        onPointerMove: (e) {
          if (!_dead) setState(() => _player = e.localPosition);
        },
        child: Stack(children: [
          CustomPaint(
            size: Size.infinite,
            painter: _Painter(parts: _parts, player: _player,
                playerPositive: _playerPositive),
          ),
          Positioned(
            top: 50, left: 0, right: 0,
            child: Column(children: [
              Text('$_score',
                  style: const TextStyle(fontSize: 56, fontWeight: FontWeight.bold)),
              Text(_dead ? 'ZAP! TAP TO RETRY' : 'best $_best',
                  style: TextStyle(
                      color: _dead ? const Color(0xFFFF6B6B) : Colors.white60)),
              const SizedBox(height: 6),
              Text('charge: ${_playerPositive ? "+ POSITIVE" : "− NEGATIVE"}',
                  style: TextStyle(
                      color: _playerPositive
                          ? const Color(0xFFFF4D6D)
                          : const Color(0xFF00BFFF),
                      fontWeight: FontWeight.bold)),
            ]),
          ),
          const Positioned(
            bottom: 30, left: 0, right: 0,
            child: Center(
              child: Text('drag to move · tap to flip charge · catch opposite, dodge same',
                  style: TextStyle(color: Colors.white38)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  final List<Particle> parts;
  final Offset player;
  final bool playerPositive;
  _Painter({required this.parts, required this.player, required this.playerPositive});
  @override
  void paint(Canvas c, Size s) {
    // grid background
    final g = Paint()..color = Colors.white.withOpacity(0.05);
    for (double x = 0; x < s.width; x += 60) {
      c.drawLine(Offset(x, 0), Offset(x, s.height), g);
    }
    for (double y = 0; y < s.height; y += 60) {
      c.drawLine(Offset(0, y), Offset(s.width, y), g);
    }
    // particles
    for (final pr in parts) {
      final col = pr.positive ? const Color(0xFFFF4D6D) : const Color(0xFF00BFFF);
      c.drawCircle(pr.p, 14, Paint()..color = col);
      c.drawCircle(pr.p, 18,
          Paint()..color = col.withOpacity(0.3));
    }
    // player aura
    final pCol = playerPositive ? const Color(0xFFFF4D6D) : const Color(0xFF00BFFF);
    c.drawCircle(player, 70, Paint()..color = pCol.withOpacity(0.10));
    c.drawCircle(player, 50, Paint()..color = pCol.withOpacity(0.18));
    c.drawCircle(player, 30, Paint()..color = pCol.withOpacity(0.35));
    c.drawCircle(player, 18, Paint()..color = pCol);
    c.drawCircle(player, 8, Paint()..color = Colors.white);
    // sign
    final tp = TextPainter(
      text: TextSpan(
        text: playerPositive ? '+' : '−',
        style: const TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, player + Offset(-tp.width/2, -tp.height/2));
  }

  @override
  bool shouldRepaint(covariant _Painter old) => true;
}
