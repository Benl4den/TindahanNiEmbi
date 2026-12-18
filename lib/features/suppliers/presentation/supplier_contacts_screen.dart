import 'package:tindahan_ni_embi/widgets/input_guidance.dart';
import 'package:flutter/material.dart';

import '../../../repositories/supplier_contacts_repository.dart';
import '../../../widgets/app_search_field.dart';

class SupplierContactsScreen extends StatefulWidget {
  const SupplierContactsScreen({super.key, required this.repository});
  final SupplierContactsRepository repository;
  @override
  State<SupplierContactsScreen> createState() => _SupplierContactsScreenState();
}

class _SupplierContactsScreenState extends State<SupplierContactsScreen> {
  final search = TextEditingController();
  bool archived = false;
  Future<void> edit([SupplierContact? item]) async {
    final name = TextEditingController(text: item?.name),
        contact = TextEditingController(text: item?.contactNumber);
    var submitted = false;
    final result = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (_, update) => AlertDialog(
          scrollable: true,
          title: Text(item == null ? 'Add Supplier' : 'Edit Supplier'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  onChanged: (_) {
                    if (submitted) update(() {});
                  },
                  decoration: InputDecoration(
                    labelText: 'Supplier name',
                    errorText: submitted && name.text.trim().isEmpty
                        ? 'Enter a supplier name.'
                        : null,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  inputFormatters: [GuidedInput.phone],
                  controller: contact,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Contact number (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (name.text.trim().isEmpty) {
                  update(() => submitted = true);
                  await guideInput(
                    d,
                    'Supplier name required',
                    'Enter the supplier or company name.',
                    controller: name,
                    action: 'Edit name',
                  );
                  return;
                }
                await widget.repository.save(
                  id: item?.id,
                  name: name.text,
                  contactNumber: contact.text,
                );
                if (d.mounted) Navigator.pop(d, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result == true && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Scaffold(
      appBar: AppBar(
        title: Text(compact ? 'Suppliers' : 'Supplier Contacts'),
        actions: [
          if (compact)
            IconButton(
              tooltip: 'Add Supplier',
              onPressed: () => edit(),
              icon: const Icon(Icons.person_add_alt_1),
            )
          else
            Padding(
              padding: const EdgeInsets.all(8),
              child: FilledButton.icon(
                onPressed: () => edit(),
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Add Supplier'),
              ),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Keep supplier names and numbers ready when you need to order stock.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            Flex(
              direction: compact ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: compact
                  ? CrossAxisAlignment.stretch
                  : CrossAxisAlignment.center,
              children: [
                if (compact)
                  AppSearchField(
                    controller: search,
                    hintText: 'Search suppliers',
                    onChanged: (_) => setState(() {}),
                  )
                else
                  Expanded(
                    child: AppSearchField(
                      controller: search,
                      hintText: 'Search suppliers',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                SizedBox(width: compact ? 0 : 12, height: compact ? 8 : 0),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ChoiceChip(
                    label: Text(archived ? 'Archived' : 'Active'),
                    selected: true,
                    onSelected: (_) => setState(() => archived = !archived),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: FutureBuilder<List<SupplierContact>>(
                future: widget.repository.list(
                  query: search.text,
                  archived: archived,
                ),
                builder: (_, s) {
                  if (s.hasError) {
                    return const Center(
                      child: Text(
                        'Could not load suppliers. Reopen this section.',
                      ),
                    );
                  }
                  if (!s.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final data = s.data!;
                  if (data.isEmpty) {
                    return Center(
                      child: Text(
                        archived
                            ? 'No archived suppliers.'
                            : 'No supplier contacts yet.',
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: data.length,
                    separatorBuilder: (_, index) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final x = data[i];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Icon(
                              archived
                                  ? Icons.inventory_2_outlined
                                  : Icons.local_shipping_outlined,
                            ),
                          ),
                          title: Text(x.name),
                          subtitle: Text(
                            x.contactNumber ?? 'No contact number saved',
                          ),
                          onTap: () => edit(x),
                          trailing: IconButton(
                            tooltip: archived
                                ? 'Restore supplier'
                                : 'Archive supplier',
                            icon: Icon(
                              archived ? Icons.restore : Icons.archive_outlined,
                            ),
                            onPressed: () async {
                              await widget.repository.archive(
                                x.id,
                                archived: !archived,
                              );
                              if (mounted) setState(() {});
                            },
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
