import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../models/resident.dart';
import '../services/supabase_service.dart';
import '../widgets/resident_card.dart';
import '../widgets/resident_register_popup.dart';

class ResidentsScreen extends StatefulWidget {
  final ValueListenable<int>? refreshNotifier;
  final VoidCallback? onOpenDrawer;

  const ResidentsScreen({super.key, this.refreshNotifier, this.onOpenDrawer});

  @override
  State<ResidentsScreen> createState() => _ResidentsScreenState();
}

class _ResidentsScreenState extends State<ResidentsScreen> {
  List<Resident> _residents = [];
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    widget.refreshNotifier?.addListener(_onRefreshRequested);
    _loadResidents();
  }

  @override
  void dispose() {
    widget.refreshNotifier?.removeListener(_onRefreshRequested);
    super.dispose();
  }

  void _onRefreshRequested() {
    if (mounted) _loadResidents();
  }

  Future<void> _loadResidents() async {
    setState(() => _isLoading = true);
    try {
      final supabase = SupabaseService();
      final residents = await supabase.getResidents(
        searchQuery: _searchQuery.isEmpty ? null : _searchQuery,
      );
      setState(() {
        _residents = residents;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _showRegisterResident() async {
    final result = await ResidentRegisterPopup.show(context);
    if (result == null) return;
    if (!mounted) return;
    try {
      final supabase = SupabaseService();
      final resident = await supabase.createResident(result);
      setState(() {
        _residents = [resident, ..._residents];
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Morador cadastrado com sucesso!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao cadastrar: $e')),
        );
      }
    }
  }

  void _editResident(Resident resident) {
    showDialog(
      context: context,
      builder: (context) => _EditResidentDialog(
        resident: resident,
        onUpdated: (updated) {
          setState(() {
            final index = _residents.indexWhere((r) => r.id == updated.id);
            if (index >= 0) {
              _residents[index] = updated;
            }
          });
        },
      ),
    );
  }

  Future<void> _deleteResident(Resident resident) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir Morador'),
        content: Text(
              'Deseja excluir "${resident.fullName}"? Esta ação não pode ser desfeita.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentRed,
                ),
                child: const Text('Excluir'),
              ),
            ],
          ),
        );

    if (confirmed != true) return;

    try {
      final supabase = SupabaseService();
      await supabase.deleteResident(resident.id);
      setState(() {
        _residents.removeWhere((r) => r.id == resident.id);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Morador excluído'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao excluir: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded),
          onPressed: widget.onOpenDrawer,
          tooltip: "Menu",
        ),
        title: const Text('Moradores'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Buscar morador...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          setState(() => _searchQuery = '');
                          _loadResidents();
                        },
                        icon: const Icon(Icons.clear),
                      )
                    : null,
              ),
              onChanged: (value) {
                _searchQuery = value;
                _loadResidents();
              },
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _residents.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            children: [
                              Icon(Icons.people_outline,
                                  size: 64, color: Colors.grey.shade400),
                              const SizedBox(height: 16),
                              Text(
                                _searchQuery.isEmpty
                                    ? 'Nenhum morador cadastrado'
                                    : 'Nenhum resultado para "$_searchQuery"',
                                style: TextStyle(
                                  fontSize: 16,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              if (_searchQuery.isEmpty) ...[
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  onPressed: _showRegisterResident,
                                  icon: const Icon(Icons.add),
                                  label: const Text('Cadastrar Primeiro Morador'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _residents.length,
                        itemBuilder: (context, index) {
                          final resident = _residents[index];
                          return ResidentCard(
                            resident: resident,
                            onEdit: () => _editResident(resident),
                            onDelete: () => _deleteResident(resident),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showRegisterResident,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _EditResidentDialog extends StatefulWidget {
  final Resident resident;
  final Function(Resident) onUpdated;

  const _EditResidentDialog({
    required this.resident,
    required this.onUpdated,
  });

  @override
  State<_EditResidentDialog> createState() => _EditResidentDialogState();
}

class _EditResidentDialogState extends State<_EditResidentDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _surnameController;
  late TextEditingController _blockController;
  late TextEditingController _apartmentController;
  late TextEditingController _whatsappController;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.resident.name);
    _surnameController = TextEditingController(text: widget.resident.surname);
    _blockController = TextEditingController(text: widget.resident.block);
    _apartmentController = TextEditingController(
        text: widget.resident.apartment);
    // Normalize WhatsApp to always have +55 prefix for Brazil
    final raw = widget.resident.whatsapp ?? '';
    final cleaned = raw.replaceAll(RegExp(r'[^\d]'), '');
    final normalized = cleaned.isEmpty
        ? ''
        : cleaned.startsWith('55')
            ? '+$cleaned'
            : '+55$cleaned';
    _whatsappController = TextEditingController(text: normalized);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _surnameController.dispose();
    _blockController.dispose();
    _apartmentController.dispose();
    _whatsappController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final supabase = SupabaseService();
      final updated = await supabase.updateResident(widget.resident.id, {
        'nome': _nameController.text.trim(),
        'sobrenome': _surnameController.text.trim(),
        'bloco': _blockController.text.trim(),
        'apartamento': _apartmentController.text.trim(),
        'whatsapp': _whatsappController.text.trim(),
      });

      widget.onUpdated(updated);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar Morador'),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(labelText: 'Nome'),
                        validator: (v) => (v == null || v.isEmpty) ? 'Obrigatório' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _surnameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(labelText: 'Sobrenome'),
                        validator: (v) => (v == null || v.isEmpty) ? 'Obrigatório' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _blockController,
                        decoration: const InputDecoration(labelText: 'Bloco'),
                        validator: (v) => (v == null || v.isEmpty) ? 'Obrigatório' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _apartmentController,
                        decoration: const InputDecoration(labelText: 'Apto'),
                        validator: (v) => (v == null || v.isEmpty) ? 'Obrigatório' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _whatsappController,
                  decoration: const InputDecoration(labelText: 'WhatsApp (opcional)'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _isLoading ? null : _save,
          child: _isLoading
              ? const SizedBox(
                  width: 16, height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Salvar'),
        ),
      ],
    );
  }
}
