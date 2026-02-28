import 'package:flutter/material.dart';

class SkeletonLoader extends StatefulWidget {

  const SkeletonLoader({
    required this.width, required this.height, super.key,
    this.borderRadius,
  });
  final double width;
  final double height;
  final BorderRadius? borderRadius;

  @override
  State<SkeletonLoader> createState() => _SkeletonLoaderState();
}

class _SkeletonLoaderState extends State<SkeletonLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    _animation = Tween<double>(
      begin: -1,
      end: 2,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = Theme.of(context).colorScheme.surfaceContainerHighest;
    final highlightColor = Theme.of(context).colorScheme.surface;

    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: baseColor,
            borderRadius: widget.borderRadius ?? BorderRadius.circular(4),
            gradient: LinearGradient(
              colors: [baseColor, highlightColor, baseColor],
              stops: [
                _animation.value - 0.3,
                _animation.value,
                _animation.value + 0.3,
              ].map((e) => e.clamp(0.0, 1.0)).toList(),
            ),
          ),
        ),
    );
  }
}

class SkeletonLine extends StatelessWidget {

  const SkeletonLine({super.key, this.width = double.infinity, this.height = 16});
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => SkeletonLoader(
      width: width,
      height: height,
      borderRadius: BorderRadius.circular(8),
    );
}

class SkeletonOrderCard extends StatelessWidget {
  const SkeletonOrderCard({super.key});

  @override
  Widget build(BuildContext context) => Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SkeletonLine(width: 100, height: 20),
                SkeletonLoader(
                  width: 80,
                  height: 24,
                  borderRadius: BorderRadius.circular(12),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const SkeletonLine(width: 150),
            const SizedBox(height: 8),
            const SkeletonLine(width: 200),
            const SizedBox(height: 8),
            const SkeletonLine(width: 120, height: 14),
            const SizedBox(height: 12),
            Row(
              children: [
                SkeletonLoader(
                  width: 60,
                  height: 28,
                  borderRadius: BorderRadius.circular(14),
                ),
                const SizedBox(width: 8),
                SkeletonLoader(
                  width: 60,
                  height: 28,
                  borderRadius: BorderRadius.circular(14),
                ),
              ],
            ),
          ],
        ),
      ),
    );
}

class SkeletonListView extends StatelessWidget {

  const SkeletonListView({super.key, this.itemCount = 5});
  final int itemCount;

  @override
  Widget build(BuildContext context) => ListView.builder(
      itemCount: itemCount,
      itemBuilder: (context, index) => const SkeletonOrderCard(),
    );
}
