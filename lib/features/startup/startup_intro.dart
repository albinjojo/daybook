import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A single lightweight entrance per app session; never a navigation route.
class StartupIntro extends StatefulWidget {
  const StartupIntro({super.key, required this.child});
  final Widget child;
  @override
  State<StartupIntro> createState() => _StartupIntroState();
}

class _StartupIntroState extends State<StartupIntro>
    with SingleTickerProviderStateMixin {
  static const portrait = AssetImage('assets/branding/dad-intro.jpg');
  late final controller =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1930),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => finished = true);
        }
      });
  bool started = false, finished = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.stop();
      finished = true;
    }
    if (started || finished) return;
    started = true;
    precacheImage(portrait, context, onError: (_, _) {}).then((_) {
      if (mounted && !finished) controller.forward();
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  double interval(double ms, double start, double end) =>
      ((ms - start) / (end - start)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    if (finished) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(child: IgnorePointer(child: widget.child)),
        Positioned.fill(
          child: BlockSemantics(
            child: Semantics(
              label: 'Welcome to Daybook',
              child: AnimatedBuilder(
                animation: controller,
                builder: (context, _) {
                  final ms = controller.value * 1930;
                  final entrance = interval(ms, 120, 970);
                  final rise = TweenSequence<double>([
                    TweenSequenceItem(
                      tween: Tween<double>(
                        begin: 1.1,
                        end: -.05,
                      ).chain(CurveTween(curve: Curves.easeOutCubic)),
                      weight: 65,
                    ),
                    TweenSequenceItem(
                      tween: Tween<double>(
                        begin: -.05,
                        end: .016,
                      ).chain(CurveTween(curve: Curves.easeInOut)),
                      weight: 17,
                    ),
                    TweenSequenceItem(
                      tween: Tween<double>(
                        begin: .016,
                        end: 0,
                      ).chain(CurveTween(curve: Curves.easeOut)),
                      weight: 18,
                    ),
                  ]).transform(entrance);
                  return Opacity(
                    opacity: 1 - interval(ms, 1650, 1930),
                    child: ColoredBox(
                      color: Colors.white,
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final size = math.min(
                            box.maxWidth * 1.08,
                            box.maxHeight * .65,
                          );
                          return Stack(
                            clipBehavior: Clip.hardEdge,
                            children: [
                              const Positioned.fill(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: RadialGradient(
                                      center: Alignment(0, .3),
                                      radius: .9,
                                      colors: [
                                        Color(0xffd4f1ff),
                                        Color(0xfff6fcff),
                                        Colors.white,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: box.maxHeight * .12,
                                left: 12,
                                right: 12,
                                child: Opacity(
                                  opacity: interval(ms, 0, 500),
                                  child: const Column(
                                    children: [
                                      Text(
                                        'WELCOME BACK',
                                        style: TextStyle(
                                          color: Color(0xff538198),
                                          fontSize: 11,
                                          letterSpacing: 4,
                                        ),
                                      ),
                                      SizedBox(height: 12),
                                      Text(
                                        'daybook',
                                        style: TextStyle(
                                          color: Color(0xff103f62),
                                          fontSize: 43,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -2,
                                        ),
                                      ),
                                      SizedBox(height: 10),
                                      Text(
                                        'Dad’s accounts. Dad’s rules.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Color(0xff537789),
                                          fontSize: 15,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: -20,
                                left: (box.maxWidth - size * .9) / 2,
                                child: Container(
                                  width: size * .9,
                                  height: size * .9,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(0x66bfe9fc),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: -5,
                                left: (box.maxWidth - size) / 2,
                                child: Transform.translate(
                                  offset: Offset(0, size * rise),
                                  child: SizedBox(
                                    width: size,
                                    height: size,
                                    child: Stack(
                                      children: [
                                        ClipPath(
                                          clipper: _DadClipper(),
                                          child: Image(
                                            image: portrait,
                                            width: size,
                                            height: size,
                                            fit: BoxFit.cover,
                                            excludeFromSemantics: true,
                                            errorBuilder: (_, _, _) =>
                                                const SizedBox.shrink(),
                                          ),
                                        ),
                                        Positioned.fill(
                                          child: CustomPaint(
                                            painter: _GlassesShine(
                                              interval(ms, 1000, 1500),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DadClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()
      ..moveTo(0, 1254)
      ..lineTo(0, 980)
      ..quadraticBezierTo(55, 915, 140, 853)
      ..quadraticBezierTo(250, 810, 364, 778)
      ..lineTo(410, 746)
      ..quadraticBezierTo(388, 690, 383, 600)
      ..lineTo(370, 520)
      ..quadraticBezierTo(355, 440, 370, 356)
      ..quadraticBezierTo(375, 295, 411, 243)
      ..quadraticBezierTo(436, 208, 470, 192)
      ..quadraticBezierTo(500, 169, 542, 160)
      ..quadraticBezierTo(600, 151, 638, 157)
      ..quadraticBezierTo(702, 148, 752, 172)
      ..quadraticBezierTo(800, 170, 839, 213)
      ..quadraticBezierTo(882, 255, 886, 318)
      ..quadraticBezierTo(909, 370, 885, 448)
      ..lineTo(874, 540)
      ..quadraticBezierTo(890, 624, 862, 697)
      ..lineTo(842, 754)
      ..quadraticBezierTo(971, 792, 1080, 860)
      ..quadraticBezierTo(1190, 910, 1254, 1020)
      ..lineTo(1254, 1254)
      ..close();
    return path.transform(
      Matrix4.diagonal3Values(size.width / 1254, size.height / 1254, 1).storage,
    );
  }

  @override
  bool shouldReclip(_DadClipper oldClipper) => false;
}

class _GlassesShine extends CustomPainter {
  _GlassesShine(this.progress);
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    canvas.save();
    canvas.scale(size.width / 1254, size.height / 1254);
    final lenses = Path()
      ..moveTo(445, 501)
      ..quadraticBezierTo(505, 476, 587, 493)
      ..lineTo(609, 510)
      ..quadraticBezierTo(602, 567, 575, 581)
      ..quadraticBezierTo(496, 605, 464, 563)
      ..close()
      ..moveTo(633, 501)
      ..quadraticBezierTo(712, 470, 810, 482)
      ..lineTo(817, 510)
      ..quadraticBezierTo(812, 564, 775, 571)
      ..quadraticBezierTo(684, 590, 653, 556)
      ..close();
    canvas.clipPath(lenses);
    canvas.translate(-500 + Curves.easeInOut.transform(progress) * 1150, 0);
    final flash = Path()
      ..moveTo(400, 430)
      ..lineTo(450, 430)
      ..lineTo(590, 630)
      ..lineTo(540, 630)
      ..close();
    canvas.drawPath(
      flash,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.transparent, Color(0xccffffff), Colors.transparent],
        ).createShader(const Rect.fromLTWH(400, 430, 190, 200)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlassesShine oldDelegate) =>
      oldDelegate.progress != progress;
}
