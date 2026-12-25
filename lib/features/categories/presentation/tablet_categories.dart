import 'package:flutter/material.dart';

import '../../../models/category.dart';
import '../../../repositories/category_repository.dart';
import '../../../widgets/app_search_field.dart';

const _icons = {
  'category': Icons.category_outlined,
  'drinks': Icons.local_drink_outlined,
  'food': Icons.restaurant,
  'rice': Icons.rice_bowl,
  'oil': Icons.water_drop_outlined,
  'tobacco': Icons.smoking_rooms,
  'home': Icons.home_outlined,
  'cleaning': Icons.cleaning_services_outlined,
  'snacks': Icons.cookie_outlined,
  'frozen': Icons.ac_unit,
  'shop': Icons.storefront,
};
const _colors = {
  'green': Colors.teal,
  'blue': Colors.blue,
  'orange': Colors.orange,
  'purple': Colors.purple,
  'red': Colors.red,
};

class TabletCategories extends StatefulWidget {
  const TabletCategories({super.key, required this.repository});
  final SqliteCategoryRepository repository;
  @override
  State<TabletCategories> createState() => _CategoriesState();
}

class _CategoriesState extends State<TabletCategories> {
  SqliteCategoryRepository get repo => widget.repository;
  late Future<List<Category>> data = repo.list(archived: true);
  String filter = 'Active', query = '';
  bool byCount = false, busy = false;
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void reload() => setState(() => data = repo.list(archived: true));
  void message(String value) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } on CategoryNotFoundException {
      if (mounted) {
        reload();
        message('Categories changed. Review the updated list.');
      }
    } on CategoryInUse {
      if (mounted) {
        reload();
        message('Move active products and supplier defaults first.');
      }
    } catch (_) {
      if (mounted) message('Could not complete this action. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([Category? c]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _Editor(repo: repo, category: c),
    );
    if (saved == true && mounted) {
      search.clear();
      query = '';
      filter = 'Active';
      reload();
      message('Category saved.');
    }
  }

  Future<void> view(Category c) async {
    final names = await repo.products(c.id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(c.name),
        content: SizedBox(
          width: 440,
          height: 320,
          child: names.isEmpty
              ? const Center(child: Text('No active products'))
              : ListView.builder(
                  itemCount: names.length,
                  itemBuilder: (_, i) => ListTile(
                    leading: const Icon(Icons.inventory_2_outlined),
                    title: Text(names[i]),
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> act(String action, Category c, List<Category> active) async {
    if (action == 'Edit') return edit(c);
    if (action == 'View products') return view(c);
    final linked = c.productCount + c.supplierCount > 0;
    final merge = action == 'Merge' || action == 'Archive' && linked;
    final moving = merge || action == 'Transfer products';
    final targets = active.where((v) => v.id != c.id).toList();
    Category? target;
    final title = merge ? 'Merge and archive' : action;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (_, refresh) => AlertDialog(
          scrollable: true,
          title: Text('$title · ${c.name}'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (moving) ...[
                  Text(
                    'Move all ${c.productCount} active products. ${merge ? "Also move ${c.supplierCount} supplier defaults and archive the source category." : "Keep both categories and supplier defaults."}',
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Stock, packaging and past transactions stay unchanged.',
                  ),
                  const SizedBox(height: 16),
                  if (targets.isEmpty)
                    const Text('Add or restore a destination category first.')
                  else
                    DropdownButtonFormField<Category>(
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Destination category',
                      ),
                      items: [
                        for (final t in targets)
                          DropdownMenuItem(
                            value: t,
                            child: Text(
                              t.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => refresh(() => target = v),
                    ),
                  if (target != null)
                    Text(
                      'Move to ${target!.name}. Restoring a category will not reverse this move.',
                    ),
                ] else
                  Text(
                    action == 'Restore'
                        ? 'Make this category available for new products again?'
                        : 'Hide this category from new products? You can restore it later.',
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
              onPressed: moving && target == null
                  ? null
                  : () => Navigator.pop(d, true),
              child: Text(title),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await repo.change(
      c.id,
      destination: target?.id,
      archiveSource: merge || action == 'Archive',
      restoreSource: action == 'Restore',
      expected: c,
    );
    if (mounted) {
      reload();
      message('Categories updated.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Categories'),
      actions: [
        FilledButton.icon(
          onPressed: busy ? null : () => run(() => edit()),
          icon: const Icon(Icons.add),
          label: const Text('Add Category'),
        ),
        const SizedBox(width: 16),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<List<Category>>(
        future: data,
        builder: (_, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: reload,
                child: const Text('Could not load categories. Try again'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snapshot.data!;
          final active = all.where((c) => !c.isArchived).toList();
          final groups = {
            'Active': active,
            'With products': active.where((c) => c.productCount > 0),
            'Empty': active.where((c) => c.productCount == 0),
            'Archived': all.where((c) => c.isArchived),
          };
          final rows = groups[filter]!
              .where((c) => c.name.toLowerCase().contains(query))
              .toList();
          if (byCount) {
            rows.sort((a, b) {
              final n = b.productCount.compareTo(a.productCount);
              return n == 0
                  ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
                  : n;
            });
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: rows.length + 1,
            itemBuilder: (_, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      children: [
                        for (final g in groups.entries)
                          ChoiceChip(
                            label: Text('${g.key}  ${g.value.length}'),
                            selected: filter == g.key,
                            onSelected: (_) => setState(() => filter = g.key),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AppSearchField(
                            controller: search,
                            hintText: 'Search categories',
                            onChanged: (v) =>
                                setState(() => query = v.trim().toLowerCase()),
                          ),
                        ),
                        const SizedBox(width: 10),
                        PopupMenuButton<bool>(
                          tooltip: 'Sort categories',
                          initialValue: byCount,
                          onSelected: (v) => setState(() => byCount = v),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: false, child: Text('Name')),
                            PopupMenuItem(
                              value: true,
                              child: Text('Product count'),
                            ),
                          ],
                          icon: const Icon(Icons.sort),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (rows.isEmpty)
                      const Center(
                        child: Text('No categories match this view.'),
                      ),
                  ],
                );
              }
              final c = rows[index - 1];
              final color = _colors[c.color] ?? Colors.teal;
              return Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  onTap: busy ? null : () => run(() => view(c)),
                  leading: CircleAvatar(
                    backgroundColor: color.withValues(alpha: .15),
                    child: Icon(_icons[c.icon] ?? Icons.category, color: color),
                  ),
                  title: Text(c.name),
                  subtitle: Text(
                    '${c.productCount} active ${c.productCount == 1 ? "product" : "products"} · ${c.preset.label}${c.supplierCount == 0 ? "" : " · Supplier defaults: ${c.supplierCount}"}',
                  ),
                  trailing: PopupMenuButton<String>(
                    enabled: !busy,
                    tooltip: 'Actions for ${c.name}',
                    onSelected: (v) => run(() => act(v, c, active)),
                    itemBuilder: (_) => [
                      for (final label in [
                        'View products',
                        if (c.isArchived)
                          'Restore'
                        else ...[
                          'Edit',
                          if (c.productCount > 0) 'Transfer products',
                          'Merge',
                          'Archive',
                        ],
                      ])
                        PopupMenuItem(value: label, child: Text(label)),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({required this.repo, this.category});
  final SqliteCategoryRepository repo;
  final Category? category;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late String name = widget.category?.name ?? '';
  late String icon = widget.category?.icon ?? 'category';
  late String color = widget.category?.color ?? 'green';
  late CategoryPreset preset =
      widget.category?.preset ?? CategoryPreset.standard;
  String? error;
  bool saving = false;
  Future<void> save() async {
    if (saving) return;
    setState(() => saving = true);
    final c = widget.category;
    try {
      await widget.repo.save(
        name,
        id: c?.id,
        expected: c?.updatedAt,
        preset: preset,
        icon: icon,
        color: color,
      );
      if (mounted) Navigator.pop(context, true);
      return;
    } on DuplicateCategoryNameException {
      error = 'Name already used. Check active and archived categories.';
    } on InvalidCategoryNameException {
      error = 'Enter a category name.';
    } on CategoryNotFoundException {
      error = 'Category changed. Close and reopen this form.';
    } catch (_) {
      error = 'Could not save category.';
    }
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      scrollable: true,
      title: Text(widget.category == null ? 'Add Category' : 'Edit Category'),
      content: SizedBox(
        width: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              initialValue: name,
              enabled: !saving,
              onChanged: (v) => name = v,
              decoration: InputDecoration(
                labelText: 'Category name',
                errorText: error,
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: 16),
            const Text('Category icon'),
            Wrap(
              children: [
                for (final i in _icons.entries)
                  IconButton(
                    tooltip: i.key,
                    isSelected: icon == i.key,
                    style: IconButton.styleFrom(
                      backgroundColor: icon == i.key
                          ? _colors[color]!.withValues(alpha: .2)
                          : null,
                    ),
                    onPressed: saving
                        ? null
                        : () => setState(() => icon = i.key),
                    icon: Icon(i.value, color: _colors[color]),
                  ),
              ],
            ),
            const Text('Color'),
            Wrap(
              children: [
                for (final t in _colors.entries)
                  IconButton(
                    tooltip: t.key,
                    onPressed: saving
                        ? null
                        : () => setState(() => color = t.key),
                    icon: Icon(
                      color == t.key
                          ? Icons.check_circle
                          : Icons.circle_outlined,
                      color: t.value,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<CategoryPreset>(
              initialValue: preset,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Default packaging preset',
              ),
              items: [
                for (final p in CategoryPreset.values)
                  DropdownMenuItem(value: p, child: Text(p.label)),
              ],
              onChanged: saving ? null : (p) => preset = p!,
            ),
            const SizedBox(height: 8),
            const Text('Applies only to newly added products.'),
            if (widget.category != null)
              Text(
                'Assigned active products: ${widget.category!.productCount}',
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
