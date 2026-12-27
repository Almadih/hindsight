import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart' hide Badge;
import 'package:flutter_svg/flutter_svg.dart';

import '../models.dart';
import '../review_logic.dart';
import '../theme.dart';
import 'badge_icon.dart';

const _names = {'P': 'pawn', 'N': 'knight', 'B': 'bishop', 'R': 'rook', 'Q': 'queen', 'K': 'king'};

int _sq(String name) => (name.codeUnitAt(1) - 49) * 8 + name.codeUnitAt(0) - 97;

/// square index (a1 = 0) -> 'wK' style piece code
Map<int, String> parsePieces(String fen) {
  final m = <int, String>{};
  var r = 7;
  for (final row in fen.split(' ')[0].split('/')) {
    var f = 0;
    for (final ch in row.split('')) {
      final n = int.tryParse(ch);
      if (n != null) {
        f += n;
      } else {
        m[r * 8 + f++] = (ch == ch.toUpperCase() ? 'w' : 'b') + ch.toUpperCase();
      }
    }
    r--;
  }
  return m;
}

/// 8x8 board. Squares are algebraic names ('e4'); [lastMove] and [arrows] are UCI.
class ChessBoard extends StatefulWidget {
  const ChessBoard({
    super.key,
    required this.fen,
    required this.size,
    this.lastMove,
    this.badge,
    this.arrows = const [],
    this.flipped = false,
    this.selected,
    this.onTap,
    this.onMove,
    this.onDropOffBoard,
    this.onSwipe,
    this.dimmed = false,
    this.freeDrag = false,
  });
  final String fen;
  final double size;
  final String? lastMove, selected;
  final Badge? badge;
  final List<String> arrows;
  final bool flipped;
  final ValueChanged<String>? onTap;
  /// Called with (from, to) when a piece is dragged and dropped.
  final void Function(String from, String to)? onMove;
  /// Called with (from) when a [freeDrag] piece is dropped outside the board.
  final void Function(String from)? onDropOffBoard;
  /// Horizontal fling that doesn't start on a piece: -1 for left, 1 for right.
  final ValueChanged<int>? onSwipe;
  /// Sideline: grey squares show we've left the game.
  final bool dimmed;
  /// Setup mode: drag any piece to any square without legal-move indicators, or drop off-board.
  final bool freeDrag;

  @override
  State<ChessBoard> createState() => _ChessBoardState();
}

class _ChessBoardState extends State<ChessBoard> {
  late Map<int, String> _pieces = parsePieces(widget.fen);
  late Map<int, int> _ids = {for (final s in _pieces.keys) s: s};
  int _next = 64;
  int? _dragFrom;
  Offset? _dragAt;
  bool _onPiece = false; // a pan that starts on a piece is never a swipe

  @override
  void didUpdateWidget(ChessBoard old) {
    super.didUpdateWidget(old);
    if (old.fen == widget.fen) return;
    final nw = parsePieces(widget.fen);
    final lm = widget.lastMove;
    final from = lm == null ? -1 : _sq(lm.substring(0, 2)), to = lm == null ? -1 : _sq(lm.substring(2, 4));
    final ids = <int, int>{};
    nw.forEach((sq, p) {
      if (sq == to && _ids.containsKey(from) && !nw.containsKey(from)) {
        ids[sq] = _ids[from]!; // the moved piece keeps its identity so it slides
      } else if (_pieces[sq] == p) {
        ids[sq] = _ids[sq]!;
      } else {
        ids[sq] = _next++;
      }
    });
    _pieces = nw;
    _ids = ids;
  }

  // Only the side to move can be dragged.
  bool _turnOf(int sq) => _pieces[sq]![0] == widget.fen.split(' ')[1];

  (int?, String)? _destKey;
  Map<int, bool> _dests = const {};

  /// Legal destinations of the piece on [from] (true = capture), cached so drag frames don't recompute them.
  Map<int, bool> _destsOf(int? from) {
    if (_destKey == (from, widget.fen)) return _dests;
    _destKey = (from, widget.fen);
    final pos = from == null ? null : positionOf(widget.fen);
    if (pos == null) return _dests = const {};
    final all = dc.makeLegalMoves(pos)[dc.Square(from!)] ?? const <dc.Square>{};
    return _dests = {
      // Castling is also listed as king-takes-own-rook: mark only the g/c square.
      for (final to in all)
        if (pos.board.sideAt(to) != pos.turn)
          to.value: _pieces.containsKey(to.value) || (_pieces[from]![1] == 'P' && to.value % 8 != from % 8),
    };
  }

  // [freeDrag] drop: off the board removes the piece.
  void _drop(String Function(Offset) nameAt) {
    final sq = _dragFrom!, at = _dragAt!;
    final from = String.fromCharCodes([97 + sq % 8, 49 + sq ~/ 8]);
    setState(() => _dragFrom = _dragAt = null);
    if (at.dx < 0 || at.dx >= widget.size || at.dy < 0 || at.dy >= widget.size) {
      widget.onDropOffBoard?.call(from);
    } else if (from != nameAt(at)) {
      widget.onMove?.call(from, nameAt(at));
    }
  }

  Offset _pos(int sq, double s) {
    final f = sq % 8, r = sq ~/ 8;
    return Offset((widget.flipped ? 7 - f : f) * s, (widget.flipped ? r : 7 - r) * s);
  }

  Widget _semSquare(int sq, double s, String? lm) {
    final name = String.fromCharCodes([97 + sq % 8, 49 + sq ~/ 8]);
    final p = _pieces[sq];
    final hints = [
      if (widget.selected == name) 'selected',
      if (!widget.freeDrag && _dests.containsKey(sq)) 'possible move',
      if (lm != null && (name == lm.substring(0, 2) || name == lm.substring(2, 4))) 'last move',
    ];
    final o = _pos(sq, s);
    return Positioned(
      left: o.dx,
      top: o.dy,
      width: s,
      height: s,
      child: Semantics(
        container: true, // one TalkBack stop per square, not one merged label
        label: '$name, ${p == null ? 'empty' : '${p[0] == 'w' ? 'white' : 'black'} ${_names[p[1]]}'}',
        hint: hints.isEmpty ? null : hints.join(', '),
        button: widget.onTap != null,
        onTap: widget.onTap == null ? null : () => widget.onTap!(name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size / 8;
    final lm = widget.lastMove;
    final to = lm == null ? null : _sq(lm.substring(2, 4));
    final badgeSize = s * 0.5;
    Widget? badge;
    if (widget.badge != null && to != null) {
      final p = _pos(to, s);
      badge = Positioned(
        left: (p.dx + s - badgeSize * 0.65).clamp(0, widget.size - badgeSize),
        top: (p.dy - badgeSize * 0.35).clamp(0, widget.size),
        child: BadgeIcon(widget.badge!, size: badgeSize),
      );
    }
    String nameAt(Offset o) {
      final x = (o.dx / s).floor().clamp(0, 7), y = (o.dy / s).floor().clamp(0, 7);
      return String.fromCharCodes([97 + (widget.flipped ? 7 - x : x), 49 + (widget.flipped ? y : 7 - y)]);
    }

    final noAnim = MediaQuery.disableAnimationsOf(context);
    final dragging = _dragFrom;
    final dests = widget.freeDrag
        ? const <int, bool>{}
        : _destsOf(widget.onMove == null ? null : dragging ?? (widget.selected == null ? null : _sq(widget.selected!)));
    final fxColor = widget.badge != null && const {Badge.brilliant, Badge.great, Badge.blunder, Badge.miss}.contains(widget.badge)
        ? badgeMeta[widget.badge]!.color
        : null;
    // freeDrag sits in scroll views, so it has its own recognizer instead of the pan.
    final pans = !widget.freeDrag && (widget.onMove != null || widget.onSwipe != null);
    final board = GestureDetector(
      onTapUp: widget.onTap == null ? null : (d) => widget.onTap!(nameAt(d.localPosition)),
      // One pan recognizer for drag and swipe: a separate outer swipe would win horizontal drags (18px slop vs the pan's 36).
      onPanStart: !pans
          ? null
          : (d) {
              final sq = _sq(nameAt(d.localPosition));
              _onPiece = _pieces.containsKey(sq);
              if (_onPiece && widget.onMove != null && _turnOf(sq)) {
                setState(() {
                  _dragFrom = sq;
                  _dragAt = d.localPosition;
                });
              }
            },
      onPanUpdate: !pans ? null : (d) {
        if (_dragFrom != null) setState(() => _dragAt = d.localPosition);
      },
      onPanEnd: !pans ? null : (d) {
        final fromSq = _dragFrom;
        if (fromSq == null) {
          final v = d.velocity.pixelsPerSecond.dx;
          if (!_onPiece && v.abs() > 300) widget.onSwipe?.call(v < 0 ? 1 : -1);
          return;
        }
        final from = String.fromCharCodes([97 + fromSq % 8, 49 + fromSq ~/ 8]);
        final at = _dragAt!;
        final to = nameAt(at);
        setState(() => _dragFrom = _dragAt = null);
        if (from != to) {
          widget.onMove?.call(from, to);
        }
      },
      onPanCancel: !pans ? null : () => setState(() {
        _dragFrom = _dragAt = null;
      }),
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: widget.arrows.isEmpty ? null : widget.arrows.map((a) => 'Best move arrow from ${a.substring(0, 2)} to ${a.substring(2, 4)}').join('. '),
          child: Stack(clipBehavior: Clip.none, children: [
          ExcludeSemantics(child: Stack(clipBehavior: Clip.none, children: [
          CustomPaint(
            size: Size.square(widget.size),
            painter: _SquaresPainter(widget.flipped, lm, widget.selected, widget.dimmed, dests),
          ),
          for (final e in _ids.entries)
            AnimatedPositioned(
              key: ValueKey(e.value),
              duration: noAnim ? Duration.zero : const Duration(milliseconds: 150),
              left: _pos(e.key, s).dx,
              top: _pos(e.key, s).dy,
              width: s,
              height: s,
              child: Opacity(opacity: e.key == dragging ? 0.3 : 1, child: SvgPicture.asset('assets/pieces/${_pieces[e.key]}.svg')),
            ),
          if (fxColor != null && to != null && !noAnim)
            Positioned(
              left: _pos(to, s).dx,
              top: _pos(to, s).dy,
              width: s,
              height: s,
              child: IgnorePointer(
                // Keyed per move so the pulse replays on every step.
                child: TweenAnimationBuilder<double>(
                  key: ValueKey('${widget.fen}$lm'),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 700),
                  builder: (_, t, _) => Transform.scale(
                    scale: 1 + 0.6 * t,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: fxColor.withValues(alpha: 0.8 * (1 - t)), width: s * 0.08),
                        color: fxColor.withValues(alpha: 0.35 * (1 - t)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          IgnorePointer(child: CustomPaint(size: Size.square(widget.size), painter: _ArrowPainter(widget.arrows, widget.flipped))),
          if (dragging != null && _dragAt != null)
            Positioned(
              left: _dragAt!.dx - s,
              top: _dragAt!.dy - s * 1.4, // lifted above the finger
              width: s * 2,
              height: s * 2,
              child: IgnorePointer(child: SvgPicture.asset('assets/pieces/${_pieces[dragging]}.svg')),
            ),
          ?badge,
          ])),
          for (var sq = 0; sq < 64; sq++) _semSquare(sq, s, lm),
        ]),
        ),
      ),
    );
    if (!widget.freeDrag || widget.onMove == null) return board;
    // Below any ancestor scroll view, so it sees each move first and can claim it.
    return RawGestureDetector(
      excludeFromSemantics: true,
      gestures: {
        _PieceDragRecognizer: GestureRecognizerFactoryWithHandlers<_PieceDragRecognizer>(
          _PieceDragRecognizer.new,
          (r) => r
            ..hasPiece = ((o) => _pieces.containsKey(_sq(nameAt(o))))
            ..onDrag = ((from, at) => setState(() {
              _dragFrom = _sq(nameAt(from));
              _dragAt = at;
            }))
            ..onDrop = (() => _drop(nameAt))
            ..onCancel = (() => setState(() => _dragFrom = _dragAt = null)),
        ),
      },
      child: board,
    );
  }
}

/// Claims a touch on a piece after a few pixels in any direction, ahead of a scroll view's 18px slop.
/// Empty squares are ignored (the page scrolls) and a shorter touch stays a tap.
class _PieceDragRecognizer extends OneSequenceGestureRecognizer {
  static const _slop = 8.0;

  late bool Function(Offset) hasPiece;
  late void Function(Offset from, Offset at) onDrag;
  late VoidCallback onDrop, onCancel;
  Offset? _down; // non-null while a pointer is tracked
  bool _dragging = false;

  @override
  bool isPointerAllowed(PointerDownEvent event) => _down == null && hasPiece(event.localPosition) && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event); // tracks with the transform, so positions stay board-local
    _down = event.localPosition;
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      if (!_dragging && (event.localPosition - _down!).distance >= _slop) {
        _dragging = true;
        resolve(GestureDisposition.accepted);
      }
      if (_dragging) onDrag(_down!, event.localPosition);
    } else if (event is PointerUpEvent) {
      if (_dragging) {
        onDrop();
      } else {
        resolve(GestureDisposition.rejected); // or the arena sweep would swallow the tap
      }
    } else if (event is PointerCancelEvent) {
      if (_dragging) onCancel();
      resolve(GestureDisposition.rejected);
    }
    stopTrackingIfPointerNoLongerDown(event);
  }

  // Winning can happen with no movement at all, so the drag starts in handleEvent.
  @override
  void acceptGesture(int pointer) {}

  @override
  void rejectGesture(int pointer) => stopTrackingPointer(pointer);

  @override
  void didStopTrackingLastPointer(int pointer) {
    _down = null;
    _dragging = false;
  }

  @override
  String get debugDescription => 'piece drag';
}

class _SquaresPainter extends CustomPainter {
  _SquaresPainter(this.flipped, this.lastMove, this.selected, this.dimmed, this.dests);
  final bool flipped, dimmed;
  final String? lastMove, selected;
  final Map<int, bool> dests;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 8;
    final hl = {
      if (lastMove != null) ...[_sq(lastMove!.substring(0, 2)), _sq(lastMove!.substring(2, 4))],
    };
    final sel = selected == null ? -1 : _sq(selected!);
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        final f = flipped ? 7 - x : x, r = flipped ? y : 7 - y;
        final lightSq = (f + r) % 2 == 1;
        final sq = r * 8 + f;
        canvas.drawRect(
          Rect.fromLTWH(x * s, y * s, s, s),
          Paint()..color = sq == sel ? kSelect : hl.contains(sq) ? kLastMove : lightSq ? (dimmed ? kBoardLightDim : kBoardLight) : (dimmed ? kBoardDarkDim : kBoardDark),
        );
        final capture = dests[sq];
        if (capture != null) {
          final mark = Paint()..color = kInk.withValues(alpha: 0.3);
          if (capture) {
            mark
              ..style = PaintingStyle.stroke
              ..strokeWidth = s * 0.085;
          }
          canvas.drawCircle(Offset((x + .5) * s, (y + .5) * s), capture ? s * (0.94 - 0.085) / 2 : s * 0.15, mark);
        }
        final ink = lightSq ? (dimmed ? kBoardDarkDim : kBoardDark) : (dimmed ? kBoardLightDim : kBoardLight);
        if (x == 0) _text(canvas, '${r + 1}', Offset(x * s + 3, y * s + 2), s * 0.22, ink);
        if (y == 7) {
          final tp = _text(canvas, String.fromCharCode(97 + f), Offset.zero, s * 0.22, ink, paint: false);
          tp.paint(canvas, Offset((x + 1) * s - tp.width - 3, (y + 1) * s - tp.height - 1));
        }
      }
    }
  }

  TextPainter _text(Canvas c, String t, Offset o, double fs, Color col, {bool paint = true}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: col, fontSize: fs, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    if (paint) tp.paint(c, o);
    return tp;
  }

  @override
  bool shouldRepaint(_SquaresPainter o) => o.flipped != flipped || o.lastMove != lastMove || o.selected != selected || o.dimmed != dimmed || o.dests != dests;
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.arrows, this.flipped);
  final List<String> arrows;
  final bool flipped;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 8;
    Offset c(String name) {
      final q = _sq(name), f = q % 8, r = q ~/ 8;
      return Offset(((flipped ? 7 - f : f) + .5) * s, ((flipped ? r : 7 - r) + .5) * s);
    }

    for (final uci in arrows) {
      final a = c(uci.substring(0, 2)), b = c(uci.substring(2, 4));
      final dir = (b - a) / (b - a).distance;
      final head = s * 0.4, tip = b - dir * s * 0.1, base = tip - dir * head;
      final perp = Offset(-dir.dy, dir.dx) * s * 0.22;
      final col = badgeMeta[Badge.best]!.color.withValues(alpha: 0.9);
      canvas.drawLine(a, base, Paint()..color = col..strokeWidth = s * 0.16..strokeCap = StrokeCap.butt);
      canvas.drawPath(Path()..moveTo(tip.dx, tip.dy)..lineTo(base.dx + perp.dx, base.dy + perp.dy)..lineTo(base.dx - perp.dx, base.dy - perp.dy)..close(), Paint()..color = col);
    }
  }

  @override
  bool shouldRepaint(_ArrowPainter o) => o.arrows != arrows || o.flipped != flipped;
}
