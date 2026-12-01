import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class ConfetesCelebracao extends StatefulWidget {
  const ConfetesCelebracao({super.key});

  @override
  State<ConfetesCelebracao> createState() => _ConfetesCelebracaoState();
}

class _ConfetesCelebracaoState extends State<ConfetesCelebracao>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animacao = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  )..forward();

  @override
  void dispose() {
    _animacao.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return const SizedBox.shrink();
    return IgnorePointer(child: CustomPaint(painter: ConfetesPainter(_animacao)));
  }
}

class ConfetesPainter extends CustomPainter {
  ConfetesPainter(this.animacao) : super(repaint: animacao);

  final Animation<double> animacao;
  static const _cores = [
    Color(0xFFFFC107), Color(0xFFEF5350), Color(0xFF42A5F5),
    Color(0xFF66BB6A), Color(0xFFAB47BC),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final tempo = animacao.value;
    if (tempo >= 1 || size.isEmpty) return;
    final origem = Offset(size.width / 2, 75);
    final opacidade = tempo < .75 ? 1.0 : (1 - tempo) / .25;
    for (var i = 0; i < 42; i++) {
      final angulo = (i / 42) * math.pi * 2;
      final distancia = (40 + (i % 5) * 17) *
          Curves.easeOut.transform((tempo * 4).clamp(0.0, 1.0));
      final queda = size.height * .72 * tempo * tempo * (0.6 + (i % 4) * .15);
      final x = origem.dx + math.cos(angulo) * distancia + math.sin(tempo * 10 + i) * 8;
      final y = origem.dy + math.sin(angulo) * distancia + queda;
      final paint = Paint()..color = _cores[i % _cores.length].withValues(alpha: opacidade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angulo + tempo * math.pi * 3);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 5, height: 9), const Radius.circular(1)),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant ConfetesPainter oldDelegate) => oldDelegate.animacao != animacao;
}
