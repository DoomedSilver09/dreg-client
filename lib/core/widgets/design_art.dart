import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The painted scene of the active design: the Jordan river winding
/// through the desert, or the walled city of Zion on its hill. Light and
/// dark (night) versions. Draws nothing in the classic design.
///
/// With [sky] false only the landscape is drawn (for the bottom of a side
/// panel), on a transparent background.
class DesignArt extends StatelessWidget {
  const DesignArt({super.key, this.sky = true, this.design});

  final bool sky;

  /// Defaults to the theme's design.
  final AppDesign? design;

  @override
  Widget build(BuildContext context) {
    final d = design ?? DesignDecor.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final CustomPainter? painter = switch (d) {
      AppDesign.jordan => JordanPainter(dark: dark, sky: sky),
      AppDesign.zion => ZionPainter(dark: dark, sky: sky),
      AppDesign.classic => null,
    };
    if (painter == null) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(painter: painter, size: Size.infinite),
      ),
    );
  }
}

void _skyAndLight(
  Canvas canvas,
  Size size, {
  required bool dark,
  required List<Color> day,
  required List<Color> night,
  required Offset at,
}) {
  final rect = Offset.zero & size;
  canvas.drawRect(
    rect,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: dark ? night : day,
      ).createShader(rect),
  );
  final r = math.min(size.width, size.height) * 0.09;
  final c = Offset(at.dx * size.width, at.dy * size.height);
  if (dark) {
    // Stars at fixed places, then the moon.
    final star = Paint()..color = Colors.white.withValues(alpha: .7);
    final rnd = math.Random(7);
    for (var i = 0; i < 40; i++) {
      final p = Offset(
        rnd.nextDouble() * size.width,
        rnd.nextDouble() * size.height * 0.5,
      );
      canvas.drawCircle(p, rnd.nextDouble() * 1.1 + 0.3, star);
    }
    canvas.drawCircle(
      c,
      r * 1.8,
      Paint()..color = const Color(0xFFE8F1F2).withValues(alpha: .08),
    );
    canvas.drawCircle(c, r * 0.8, Paint()..color = const Color(0xFFEDEFE6));
    canvas.drawCircle(
      c + Offset(r * 0.35, -r * 0.15),
      r * 0.7,
      Paint()..color = (night.first),
    );
  } else {
    canvas.drawCircle(
      c,
      r * 2.2,
      Paint()..color = const Color(0xFFFFE2A8).withValues(alpha: .35),
    );
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFFFFD58A));
  }
}

/// A smooth ridge from the left to the right edge through [ys] (fractions
/// of the height, evenly spaced), filled down to the bottom.
Path _ridge(Size size, List<double> ys) {
  final path = Path()..moveTo(0, size.height);
  final step = size.width / (ys.length - 1);
  path.lineTo(0, ys.first * size.height);
  for (var i = 1; i < ys.length; i++) {
    final x0 = (i - 1) * step;
    final x1 = i * step;
    path.cubicTo(
      x0 + step / 2,
      ys[i - 1] * size.height,
      x1 - step / 2,
      ys[i] * size.height,
      x1,
      ys[i] * size.height,
    );
  }
  return path
    ..lineTo(size.width, size.height)
    ..close();
}

/// The Jordan: desert hills, a winding river with reeds on its banks, a
/// palm, the sun (or the moon over a night river).
class JordanPainter extends CustomPainter {
  const JordanPainter({required this.dark, this.sky = true});

  final bool dark;
  final bool sky;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (sky) {
      _skyAndLight(
        canvas,
        size,
        dark: dark,
        day: const [Color(0xFFCDEFF2), Color(0xFFFBE7C6)],
        night: const [Color(0xFF06131A), Color(0xFF133241)],
        at: const Offset(0.92, 0.2),
      );
    }
    final top = sky ? 0.0 : 0.25;
    double y(double f) => top + f * (1 - top);

    canvas.drawPath(
      _ridge(size, [y(.52), y(.44), y(.5), y(.4), y(.48)]),
      Paint()..color = dark ? const Color(0xFF1E3A44) : const Color(0xFFE6CD9E),
    );
    canvas.drawPath(
      _ridge(size, [y(.62), y(.66), y(.58), y(.64), y(.6)]),
      Paint()..color = dark ? const Color(0xFF183039) : const Color(0xFFD4AC70),
    );
    // Green banks along the river.
    final banks = Path()
      ..moveTo(-w * .05, h)
      ..cubicTo(w * .25, h * y(.7), w * .55, h * y(.92), w * 1.05, h * y(.64))
      ..lineTo(w * 1.05, h)
      ..close();
    canvas.drawPath(
      banks,
      Paint()..color = dark ? const Color(0xFF223D26) : const Color(0xFF93AE5A),
    );
    // The river: wide in front, narrowing into the distance.
    final river = Path()
      ..moveTo(w * .05, h)
      ..cubicTo(w * .3, h * y(.78), w * .55, h * y(.98), w * 1.05, h * y(.7))
      ..lineTo(w * 1.05, h * y(.76))
      ..cubicTo(w * .7, h * y(1.02), w * .45, h * y(.9), w * .42, h)
      ..close();
    final bounds = river.getBounds();
    canvas.drawPath(
      river,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: dark
              ? const [Color(0xFF1F6F7A), Color(0xFF0C3D46)]
              : const [Color(0xFF55C2CB), Color(0xFF0B6E79)],
        ).createShader(bounds),
    );
    // Ripples.
    final ripple = Paint()
      ..color = Colors.white.withValues(alpha: dark ? .18 : .45)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6;
    for (final (fx, fy, len) in const [
      (.28, .9, .06),
      (.5, .93, .05),
      (.72, .84, .05),
      (.88, .76, .035),
      (.36, .97, .07),
    ]) {
      final p = Offset(w * fx, h * y(fy));
      canvas.drawLine(p, p + Offset(w * len, -h * .006), ripple);
    }
    // Reeds on both banks.
    final reed = Paint()
      ..color = dark ? const Color(0xFF3F6B33) : const Color(0xFF5C7A2E)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final head = Paint()
      ..color = dark ? const Color(0xFF6B5A3A) : const Color(0xFF8A6A3A);
    for (final (fx, fy) in const [
      (.04, .86),
      (.07, .9),
      (.1, .84),
      (.6, .86),
      (.63, .82),
      (.66, .86),
      (.93, .72),
      (.96, .7),
    ]) {
      final base = Offset(w * fx, h * y(fy));
      final tip = base + Offset(w * .006, -h * .12);
      canvas.drawLine(base, tip, reed);
      canvas.drawOval(
        Rect.fromCenter(center: tip, width: 3.2, height: h * .03),
        head,
      );
    }
    _palm(canvas, Offset(w * .16, h * y(.7)), h * .3);
  }

  void _palm(Canvas canvas, Offset foot, double height) {
    final trunk = Paint()
      ..color = dark ? const Color(0xFF3A2F22) : const Color(0xFF7A5A3A)
      ..strokeWidth = math.max(2.5, height * .05)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final top = foot + Offset(height * .12, -height);
    canvas.drawPath(
      Path()
        ..moveTo(foot.dx, foot.dy)
        ..quadraticBezierTo(
          foot.dx + height * .02,
          top.dy + height * .5,
          top.dx,
          top.dy,
        ),
      trunk,
    );
    final frond = Paint()
      ..color = dark ? const Color(0xFF2E5530) : const Color(0xFF4E7A2E)
      ..strokeWidth = math.max(2, height * .035)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final a in const [-2.6, -2.0, -1.3, -0.6, 0.0]) {
      final end = top + Offset(math.cos(a), math.sin(a) + .9) * height * .32;
      final mid = top + Offset(math.cos(a), math.sin(a) - .2) * height * .2;
      canvas.drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy),
        frond,
      );
    }
  }

  @override
  bool shouldRepaint(JordanPainter old) => old.dark != dark || old.sky != sky;
}

/// Zion: the city on its hill — stone walls with battlements, towers, a
/// gate, a golden dome, cypresses and olive trees; at night with lit
/// windows under the stars.
class ZionPainter extends CustomPainter {
  const ZionPainter({required this.dark, this.sky = true});

  final bool dark;
  final bool sky;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (sky) {
      _skyAndLight(
        canvas,
        size,
        dark: dark,
        day: const [Color(0xFFBFD9F2), Color(0xFFF7EBD3)],
        night: const [Color(0xFF0B1222), Color(0xFF1E2A45)],
        at: const Offset(0.92, 0.18),
      );
    }
    final top = sky ? 0.0 : 0.2;
    double y(double f) => top + f * (1 - top);

    // Mount Zion.
    canvas.drawPath(
      _ridge(size, [y(.7), y(.6), y(.56), y(.6), y(.72)]),
      Paint()..color = dark ? const Color(0xFF2A2A33) : const Color(0xFFC2AE80),
    );

    final stone = dark ? const Color(0xFF4A4436) : const Color(0xFFE9DBB8);
    final joint = dark ? const Color(0xFF5B5442) : const Color(0xFFCDBB92);
    final shade = dark ? const Color(0xFF15120C) : const Color(0xFF6B5636);
    final wallTop = h * y(.58);
    final wallBottom = h * y(.8);
    final unit = math.max(6.0, w * .012);

    // Golden dome behind the wall.
    final domeC = Offset(w * .62, wallTop - unit * 2.2);
    final domeR = unit * 3.2;
    canvas.drawRect(
      Rect.fromLTRB(
        domeC.dx - domeR * .9,
        domeC.dy,
        domeC.dx + domeR * .9,
        wallTop + 1,
      ),
      Paint()..color = dark ? const Color(0xFF3B5578) : const Color(0xFF6E93B8),
    );
    final domeRect = Rect.fromCircle(center: domeC, radius: domeR);
    canvas.drawArc(
      domeRect,
      math.pi,
      math.pi,
      true,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFFE9C46A), Color(0xFF9C7A2A)]
              : const [Color(0xFFFFE08A), Color(0xFFC49A2C)],
        ).createShader(domeRect),
    );

    void battlements(double left, double right, double topY) {
      final p = Paint()..color = stone;
      for (var x = left; x + unit <= right; x += unit * 2) {
        canvas.drawRect(Rect.fromLTWH(x, topY - unit, unit, unit), p);
      }
    }

    void blocks(Rect r) {
      final p = Paint()
        ..color = joint
        ..strokeWidth = 1;
      final rowH = unit * 1.1;
      var row = 0;
      for (var yy = r.top + rowH; yy < r.bottom; yy += rowH, row++) {
        canvas.drawLine(Offset(r.left, yy), Offset(r.right, yy), p);
        for (
          var x = r.left + (row.isEven ? 0 : unit * 1.5);
          x < r.right;
          x += unit * 3
        ) {
          canvas.drawLine(Offset(x, yy - rowH), Offset(x, yy), p);
        }
      }
    }

    // The wall.
    final wall = Rect.fromLTRB(w * .04, wallTop, w * .96, wallBottom);
    canvas.drawRect(wall, Paint()..color = stone);
    blocks(wall);
    battlements(wall.left, wall.right, wallTop);

    // Towers.
    for (final (fx, fw, fh) in const [
      (.14, .07, .16),
      (.42, .1, .2),
      (.82, .07, .15),
    ]) {
      final t = Rect.fromLTWH(
        w * fx,
        wallTop - h * fh,
        w * fw,
        wallBottom - wallTop + h * fh,
      );
      canvas.drawRect(t, Paint()..color = stone);
      blocks(t);
      battlements(t.left, t.right, t.top);
      // Arrow slit / lit window.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(t.center.dx, t.top + h * fh * .45),
            width: unit * .7,
            height: unit * 1.8,
          ),
          Radius.circular(unit),
        ),
        Paint()..color = dark ? const Color(0xFFF2C76B) : shade,
      );
    }
    // The gate in the middle tower.
    final gx = w * .47;
    final gw = w * .05;
    final gate = Path()
      ..moveTo(gx - gw / 2, wallBottom)
      ..lineTo(gx - gw / 2, wallBottom - h * .09)
      ..arcToPoint(
        Offset(gx + gw / 2, wallBottom - h * .09),
        radius: Radius.circular(gw / 2),
      )
      ..lineTo(gx + gw / 2, wallBottom)
      ..close();
    canvas.drawPath(gate, Paint()..color = shade);
    if (dark) {
      // Windows lit along the wall.
      final lit = Paint()
        ..color = const Color(0xFFF2C76B).withValues(alpha: .85);
      for (final fx in const [.08, .27, .33, .58, .66, .74, .9]) {
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(w * fx, wallTop + (wallBottom - wallTop) * .4),
            width: unit * .6,
            height: unit * .9,
          ),
          lit,
        );
      }
    }
    // Ground in front, cypresses and olive trees.
    canvas.drawPath(
      _ridge(size, [y(.82), y(.86), y(.8), y(.84)]),
      Paint()..color = dark ? const Color(0xFF1A1A20) : const Color(0xFFD9C9A0),
    );
    final cypress = Paint()
      ..color = dark ? const Color(0xFF1F3020) : const Color(0xFF4E6B2F);
    for (final fx in const [.06, .3, .36, .7, .93]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * fx, h * y(.8)),
          width: unit * 1.6,
          height: h * .17,
        ),
        cypress,
      );
    }
    final olive = Paint()
      ..color = dark ? const Color(0xFF2D3B2A) : const Color(0xFF8C9A62);
    for (final fx in const [.2, .56, .84]) {
      final c = Offset(w * fx, h * y(.86));
      canvas.drawCircle(c, unit * 1.6, olive);
      canvas.drawCircle(c + Offset(unit * 1.3, unit * .3), unit * 1.3, olive);
      canvas.drawCircle(c + Offset(-unit * 1.2, unit * .4), unit * 1.2, olive);
    }
  }

  @override
  bool shouldRepaint(ZionPainter old) => old.dark != dark || old.sky != sky;
}

/// A thin decorative edge under the app bar: river waves (Jordan) or
/// battlements (Zion).
class DesignEdge extends StatelessWidget implements PreferredSizeWidget {
  const DesignEdge({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(6);

  @override
  Widget build(BuildContext context) {
    final design = DesignDecor.of(context);
    if (design == AppDesign.classic) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: CustomPaint(
        size: preferredSize,
        painter: _EdgePainter(
          design,
          scheme.primary.withValues(alpha: .35),
          scheme.tertiary.withValues(alpha: .25),
        ),
      ),
    );
  }
}

class _EdgePainter extends CustomPainter {
  const _EdgePainter(this.design, this.a, this.b);

  final AppDesign design;
  final Color a;
  final Color b;

  @override
  void paint(Canvas canvas, Size size) {
    if (design == AppDesign.jordan) {
      for (final (color, shift, amp) in [(b, 9.0, 1.6), (a, 0.0, 2.2)]) {
        final p = Path()..moveTo(0, size.height / 2);
        for (var x = 0.0; x <= size.width; x += 4) {
          p.lineTo(x, size.height / 2 + math.sin((x + shift) / 14) * amp);
        }
        canvas.drawPath(
          p,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    } else {
      final p = Paint()..color = a;
      canvas.drawRect(Rect.fromLTWH(0, size.height - 2, size.width, 2), p);
      for (var x = 0.0; x < size.width; x += 16) {
        canvas.drawRect(Rect.fromLTWH(x, size.height - 6, 8, 4), p);
      }
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) =>
      old.design != design || old.a != a || old.b != b;
}
