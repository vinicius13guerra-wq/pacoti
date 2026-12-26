import 'dart:async';

import 'package:flutter/material.dart';
import '../models/resident.dart';

class ResidentSearch extends StatefulWidget {
  final Function(Resident) onResidentSelected;
  final String hintText;
  final bool autofocus;

  const ResidentSearch({
    super.key,
    required this.onResidentSelected,
    this.hintText = 'Buscar morador...',
    this.autofocus = false,
  });

  @override
  State<ResidentSearch> createState() => _ResidentSearchState();
}

class _ResidentSearchState extends State<ResidentSearch> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  List<Resident> _results = [];
  bool _isLoading = false;
  bool _showResults = false;

  /// Debounce (item 9): espera ~300ms sem tecla nova antes de
  /// disparar a busca — antes cada tecla recarregava.
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// Chamado a cada tecla: cancela o timer anterior e agenda a
  /// busca 300ms depois da última tecla. Query vazia dispara na
  /// hora (limpar o campo não deve esperar o debounce).
  void _onQueryChanged(String query) {
    _debounce?.cancel();
    if (query.isEmpty) {
      _search(query);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _search(query);
    });
  }

  Future<void> _search(String query) async {
    if (query.isEmpty) {
      setState(() {
        _results = [];
        _showResults = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _showResults = true;
    });

    // Use SupabaseService to search
    // This will be provided via context
    try {
      // We'll use a callback approach - the parent provides the search capability
      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _results = [];
        _isLoading = false;
      });
    }
  }

  void _selectResident(Resident resident) {
    _controller.text = resident.fullName;
    setState(() {
      _showResults = false;
    });
    widget.onResidentSelected(resident);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          onChanged: _onQueryChanged,
          decoration: InputDecoration(
            hintText: widget.hintText,
            prefixIcon: Icon(
              Icons.search,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            suffixIcon: _controller.text.isNotEmpty
                ? IconButton(
                    onPressed: () {
                      _debounce?.cancel();
                      _controller.clear();
                      setState(() {
                        _results = [];
                        _showResults = false;
                      });
                    },
                    icon: Icon(
                      Icons.clear,
                      color:
                          Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  )
                : null,
          ),
        ),
        if (_showResults) _buildResultsList(),
      ],
    );
  }

  Widget _buildResultsList() {
    return Container(
      constraints: const BoxConstraints(maxHeight: 300),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListView.builder(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _results.length + (_isLoading ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == _results.length && _isLoading) {
            return const Padding(
              padding: EdgeInsets.all(16.0),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }

          final resident = _results[index];
          return ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 20,
              backgroundColor:
                  Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Text(
                resident.name[0].toUpperCase(),
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface),
              ),
            ),
            title: Text(
              resident.fullName,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            subtitle: Text(
              'Bloco ${resident.block}, Apto ${resident.apartment}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            onTap: () => _selectResident(resident),
          );
        },
      ),
    );
  }
}
