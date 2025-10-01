import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode, rootBundle;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const QuadraDashApp());
}

class QuadraDashApp extends StatelessWidget {
  const QuadraDashApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'QuadraDash',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const MenuPage(),
    );
  }
}

class MenuPage extends StatelessWidget {
  const MenuPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF201C2B), Color(0xFF3F2C65)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('QuadraDash', style: TextStyle(fontSize: 40, color: Colors.white, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                const Text('Runner 1-toque • feito no Brasil', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 30),
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const LevelSelectPage()));
                  },
                  child: const Text('Jogar'),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () => showAboutDialog(
                    context: context,
                    applicationName: 'QuadraDash',
                    applicationVersion: '1.1.0',
                    children: const [
                      Text('Sem anúncios • Sem coleta de dados • 20 fases'),
                    ],
                  ),
                  child: const Text('Sobre'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LevelSelectPage extends StatelessWidget {
  const LevelSelectPage({super.key});

  @override
  Widget build(BuildContext context) {
    final levels = List.generate(20, (i) => 'level${i+1}.json');
    return Scaffold(
      appBar: AppBar(title: const Text('Fases')),
      body: ListView.separated(
        itemCount: levels.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) {
          return ListTile(
            title: Text('Fase ${i+1}'),
            subtitle: Text(levels[i]),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GamePage(levelPath: 'assets/levels/${levels[i]}', levelIndex: i))),
          );
        },
      ),
    );
  }
}

class GamePage extends StatefulWidget {
  final String levelPath;
  final int levelIndex;
  const GamePage({super.key, required this.levelPath, required this.levelIndex});

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final GameState game = GameState();
  bool paused = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      if (!paused) {
        setState(() {
          final dt = (1/60).clamp(0.0, 1/30);
          game.update(dt);
        });
      }
    });
    _load();
  }

  Future<void> _load() async {
    final jsonStr = await rootBundle.loadString(widget.levelPath);
    game.speed = 260 + widget.levelIndex * 6.0;
    game.loadLevel(jsonStr);
    _ticker.start();
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => game.bufferJump(),
        onTapUp: (_) => game.cutJump(),
        child: LayoutBuilder(
          builder: (context, c) {
            game.size = Size(c.maxWidth, c.maxHeight);
            return Stack(
              children: [
                CustomPaint(size: Size.infinite, painter: GamePainter(game)),
                SafeArea(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                      ),
                      Row(
                        children: [
                          Container(
                            margin: const EdgeInsets.only(right: 8, top: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                            child: Text(
                              game.gameOver ? (game.win ? 'Concluído!' : 'Game Over') : (paused ? 'Pausado' : 'Toque para pular'),
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(() => paused = !paused),
                            icon: Icon(paused ? Icons.play_arrow : Icons.pause, color: Colors.white),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (game.gameOver)
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(game.win ? 'Parabéns!' : 'Game Over', style: const TextStyle(fontSize: 32, color: Colors.white, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 12),
                        ElevatedButton(onPressed: () { game.reset(); setState(() {}); }, child: const Text('Tentar de novo')),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class GameState {
  Size size = Size.zero;
  double gravity = 2500;
  double ground = 140;
  double speed = 280;
  Rect player = const Rect.fromLTWH(60, 0, 36, 36);
  double vy = 0;
  bool grounded = false;
  bool gameOver = false;
  bool win = false;
  double cameraX = 0;
  double levelLength = 2400;
  List<Obstacle> obstacles = [];

  double _coyoteTime = 0.08;
  double _jumpBuffer = 0.12;
  double _coyoteTimer = 0;
  double _bufferTimer = 0;
  bool _jumpHeld = false;

  void loadLevel(String jsonStr) {
    final data = json.decode(jsonStr) as Map<String, dynamic>;
    levelLength = (data['length'] ?? 2400).toDouble();
    obstacles = (data['obstacles'] as List).map((e) => Obstacle.fromJson(e)).toList();
    reset();
  }

  void reset() {
    gameOver = false; win = false;
    player = Rect.fromLTWH(60, 0, 36, 36);
    vy = 0; grounded = false;
    cameraX = 0;
    _coyoteTimer = 0; _bufferTimer = 0; _jumpHeld = false;
  }

  void bufferJump() {
    _bufferTimer = _jumpBuffer;
    _jumpHeld = true;
  }
  void cutJump() {
    _jumpHeld = false;
    if (vy < -220) {
      vy = -220;
    }
  }

  void _doJump() {
    vy = -900;
    grounded = false;
    _coyoteTimer = 0;
    _bufferTimer = 0;
  }

  void update(double dt) {
    if (size == Size.zero || gameOver) return;

    cameraX += speed * dt;
    if (cameraX + size.width >= levelLength) {
      gameOver = true; win = true;
      return;
    }

    if (!grounded) {
      _coyoteTimer = (_coyoteTimer - dt).clamp(0, _coyoteTime);
    }
    if (_bufferTimer > 0) {
      _bufferTimer = (_bufferTimer - dt).clamp(0, _jumpBuffer);
    }

    vy += gravity * dt;
    var py = player.top + vy * dt;
    final groundY = size.height - ground - player.height;
    grounded = false;
    if (py >= groundY) {
      py = groundY;
      vy = 0;
      grounded = true;
      _coyoteTimer = _coyoteTime;
    }
    player = player.shift(Offset(0, py - player.top));

    if (_bufferTimer > 0 && (grounded || _coyoteTimer > 0)) {
      _doJump();
    }

    final viewRect = Rect.fromLTWH(cameraX - 50, 0, size.width + 100, size.height);
    for (final ob in obstacles) {
      final r = ob.rect;
      if (!viewRect.overlaps(r)) continue;
      final playerWorld = player.shift(Offset(cameraX, 0));

      if (ob.type == ObstacleType.block) {
        if (playerWorld.overlaps(r)) {
          final prevBottom = playerWorld.bottom - vy * dt;
          if (prevBottom <= r.top + 6 && vy >= 0) {
            final newTop = r.top - player.height;
            final dy = newTop - player.top;
            player = player.shift(Offset(0, dy));
            vy = 0; grounded = true; _coyoteTimer = _coyoteTime;
          } else {
            gameOver = true;
          }
        }
      } else if (ob.type == ObstacleType.spike) {
        final forgiving = playerWorld.deflate(4);
        if (_rectTriangleOverlap(forgiving, r)) {
          gameOver = true;
        }
      }
    }
  }

  bool _rectTriangleOverlap(Rect a, Rect tri) {
    final apex = Offset(tri.center.dx, tri.top);
    final leftBase = Offset(tri.left, tri.bottom);
    final rightBase = Offset(tri.right, tri.bottom);
    bool inside(Offset p) {
      final area1 = (leftBase.dx - apex.dx) * (p.dy - apex.dy) - (leftBase.dy - apex.dy) * (p.dx - apex.dx);
      final area2 = (apex.dx - rightBase.dx) * (p.dy - rightBase.dy) - (apex.dy - rightBase.dy) * (p.dx - rightBase.dx);
      return area1 <= 0 && area2 <= 0 && p.dy <= leftBase.dy;
    }
    for (final p in [a.topLeft, a.topRight, a.bottomLeft, a.bottomRight]) {
      if (inside(p)) return true;
    }
    for (final p in [apex, leftBase, rightBase]) {
      if (a.contains(p)) return true;
    }
    return false;
  }
}

enum ObstacleType { block, spike }

class Obstacle {
  final ObstacleType type;
  final Rect rect;
  Obstacle({required this.type, required this.rect});

  factory Obstacle.fromJson(Map<String, dynamic> j) {
    final t = (j['type'] as String).toLowerCase();
    final x = (j['x'] as num).toDouble();
    final y = (j['y'] as num).toDouble();
    final w = (j['w'] as num).toDouble();
    final h = (j['h'] as num).toDouble();
    return Obstacle(
      type: t == 'spike' ? ObstacleType.spike : ObstacleType.block,
      rect: Rect.fromLTWH(x, y, w, h),
    );
  }
}

class GamePainter extends CustomPainter {
  final GameState game;
  GamePainter(this.game);

  @override
  void paint(Canvas canvas, Size size) {
    final cam = game.cameraX;

    final bg = Paint()..shader = const LinearGradient(
      colors: [Color(0xFF1B1730), Color(0xFF341E5F)],
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
    ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bg);

    final starPaint = Paint()..color = Colors.white.withOpacity(0.25);
    for (int i=0; i<40; i++) {
      final sx = (i * 160 - (cam * 0.2)) % (size.width + 160) - 40;
      final sy = 40 + (i * 37) % (size.height - 250);
      canvas.drawCircle(Offset(sx.toDouble(), sy.toDouble()), 1.5, starPaint);
    }

    final groundY = size.height - game.ground;
    final groundPaint = Paint()..color = const Color(0xFF221A3A);
    canvas.drawRect(Rect.fromLTWH(0, groundY, size.width, game.ground), groundPaint);

    final pct = ((cam + size.width) / game.levelLength).clamp(0.0, 1.0);
    canvas.drawRect(Rect.fromLTWH(20, 20, size.width - 40, 6), Paint()..color = Colors.white24);
    canvas.drawRect(Rect.fromLTWH(20, 20, (size.width - 40) * pct, 6), Paint()..color = Colors.lightBlueAccent);

    for (final ob in game.obstacles) {
      final r = ob.rect.shift(Offset(-cam, 0));
      if (!r.overlaps(Rect.fromLTWH(-50, 0, size.width + 100, size.height))) continue;
      if (ob.type == ObstacleType.block) {
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)), Paint()..color = const Color(0xFF6C4DD4));
      } else {
        final path = Path()
          ..moveTo(r.center.dx, r.top)
          ..lineTo(r.left, r.bottom)
          ..lineTo(r.right, r.bottom)
          ..close();
        canvas.drawPath(path, Paint()..color = const Color(0xFFE04C86));
      }
    }

    final player = game.player;
    final cube = RRect.fromRectAndRadius(player, const Radius.circular(6));
    canvas.drawRRect(cube, Paint()..color = Colors.yellowAccent);
    canvas.drawCircle(Offset(player.center.dx + 6, player.center.dy - 6), 3, Paint()..color = Colors.black87);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}