import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';

/// Lista editable de opciones (categorías, métodos de pago): agregar, renombrar,
/// eliminar y reordenar.
class OptionsListScreen extends StatefulWidget {
  const OptionsListScreen({
    super.key,
    required this.title,
    required this.itemLabel,
    required this.initial,
    required this.defaults,
    required this.onChanged,
  });

  final String title;
  final String itemLabel;
  final List<String> initial;
  final List<String> defaults;
  final Future<void> Function(List<String>) onChanged;

  @override
  State<OptionsListScreen> createState() => _OptionsListScreenState();
}

class _OptionsListScreenState extends State<OptionsListScreen> {
  late List<String> _items = [...widget.initial];

  Future<void> _commit(List<String> items) async {
    setState(() => _items = items);
    await widget.onChanged(items);
  }

  bool _exists(String name, [int? except]) {
    for (var i = 0; i < _items.length; i++) {
      if (i != except && _items[i].toLowerCase() == name.toLowerCase()) return true;
    }
    return false;
  }

  Future<void> _add() async {
    final name = await textInputDialog(context, title: 'Nueva ${widget.itemLabel}', confirm: 'Agregar');
    if (name == null || name.isEmpty) return;
    if (_exists(name)) {
      if (mounted) showSnack(context, 'Ya existe "$name".', error: true);
      return;
    }
    await _commit([..._items, name]);
  }

  Future<void> _rename(int i) async {
    final name = await textInputDialog(context, title: 'Renombrar', initial: _items[i]);
    if (name == null || name.isEmpty) return;
    if (_exists(name, i)) {
      if (mounted) showSnack(context, 'Ya existe "$name".', error: true);
      return;
    }
    await _commit([for (var k = 0; k < _items.length; k++) k == i ? name : _items[k]]);
  }

  Future<void> _delete(int i) async {
    final ok = await confirmDialog(
      context,
      title: 'Eliminar',
      message: '"${_items[i]}" dejará de aparecer como opción. Los comprobantes que ya la usan la conservan.',
      confirm: 'Eliminar',
      destructive: true,
    );
    if (!ok) return;
    await _commit([..._items]..removeAt(i));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          PopupMenuButton<String>(
            onSelected: (_) async {
              final ok = await confirmDialog(
                context,
                title: 'Restablecer',
                message: 'Se restaurará la lista inicial.',
                confirm: 'Restablecer',
              );
              if (ok) await _commit([...widget.defaults]);
            },
            itemBuilder: (_) => const [PopupMenuItem(value: 'reset', child: Text('Restablecer lista'))],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Agregar'),
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.only(bottom: 96, top: 8),
        itemCount: _items.length,
        onReorderItem: (o, n) {
          final list = [..._items];
          list.insert(n, list.removeAt(o));
          _commit(list);
        },
        itemBuilder: (context, i) => ListTile(
          key: ValueKey('${_items[i]}_$i'),
          title: Text(_items[i]),
          onTap: () => _rename(i),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(tooltip: 'Eliminar', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(i)),
              ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_handle)),
            ],
          ),
        ),
      ),
    );
  }
}
