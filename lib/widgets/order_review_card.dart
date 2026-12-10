import 'package:flutter/material.dart';
import '../services/order_service.dart';
import '../core/fastgo_colors.dart';

class OrderReviewCard extends StatefulWidget {
  const OrderReviewCard({super.key, required this.orderId});
  final String orderId;

  @override
  State<OrderReviewCard> createState() => _OrderReviewCardState();
}

class _OrderReviewCardState extends State<OrderReviewCard> {
  final _comment = TextEditingController();
  int _rating = 0;
  bool _loading = true;
  bool _saving = false;
  Map<String, dynamic>? _review;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final review = await OrderService.getReview(widget.orderId);
      if (mounted) {
        setState(() {
          _review = review;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No pudimos consultar tu valoración.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_saving || _rating == 0) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await OrderService.submitReview(widget.orderId, _rating, _comment.text);
      if (!mounted) return;
      await _load();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'No pudimos confirmar el envío de la valoración. Consulta el estado antes de reintentar.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = FastGoColors.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Column(
        children: [
          Text(_error!),
          TextButton(
            onPressed: _load,
            child: const Text('Consultar valoración'),
          ),
        ],
      );
    }
    final review = _review;
    final rating = (review?['rating'] as num?)?.toInt() ?? _rating;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              review == null
                  ? '¿Cómo fue tu pedido?'
                  : 'Gracias por tu valoración',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: colors.text,
              ),
            ),
            Wrap(
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    tooltip: '$i de 5 estrellas',
                    onPressed: review != null || _saving
                        ? null
                        : () => setState(() => _rating = i),
                    icon: Icon(
                      i <= rating
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: i <= rating ? Colors.amber : colors.textSecondary,
                    ),
                  ),
              ],
            ),
            if (review == null) ...[
              TextField(
                controller: _comment,
                maxLength: 500,
                maxLines: 2,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Comentario (opcional)',
                ),
              ),
              FilledButton(
                onPressed: _rating == 0 || _saving ? null : _submit,
                child: Text(_saving ? 'Enviando…' : 'Enviar valoración'),
              ),
            ] else if (review['comment'] is String)
              Text(review['comment'] as String),
          ],
        ),
      ),
    );
  }
}
