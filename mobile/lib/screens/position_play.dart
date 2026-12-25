import 'package:material_ui/material_ui.dart';

import '../models.dart';

// Placeholder: replaced by the real play screen at merge.
class PositionPlayScreen extends StatefulWidget {
  const PositionPlayScreen({super.key, required this.fen, this.eval});
  final String fen;
  final Future<PositionEval> Function(String fen)? eval;

  @override
  State<PositionPlayScreen> createState() => _PositionPlayScreenState();
}

class _PositionPlayScreenState extends State<PositionPlayScreen> {
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(), body: Text(widget.fen));
}
