import 'package:flutter/material.dart';
import 'package:primhub/localization/app_locale.dart';
import 'package:primhub/api/access_control.dart';
import 'package:primhub/ui/Shared_Custom/custom_button.dart';
import 'package:primhub/ui/Shared_Custom/custom_modal.dart';
import 'package:primhub/ui/Shared_Custom/custom_toast.dart';
import 'package:primhub/ui/pages/Support/Requests/request_functions.dart'; // Para priorityMap
import 'package:primhub/api/global_cache.dart';
import 'package:primhub/ui/pages/Projects/Documents/documents_logic.dart';
import 'package:primhub/api/token.dart';
import 'package:flutter_localization/flutter_localization.dart';

/// Data class to hold filter state for requests.
class RequestFilterModel {
  final List<int> bpIds;
  final List<String> levels;
  final List<String> statuses;
  final List<int> statusIds;
  final List<String> situations;
  final List<int> salesRepIds;
  final List<int> userIds;
  final List<int> requestTypeIds;
  final List<int> categoryIds;
  final List<int> productChipIds;
  final DateTime? createdFrom;
  final DateTime? createdTo;

  const RequestFilterModel({
    this.bpIds = const [],
    this.levels = const [],
    this.statuses = const [],
    this.statusIds = const [],
    this.situations = const [],
    this.salesRepIds = const [],
    this.userIds = const [],
    this.requestTypeIds = const [],
    this.categoryIds = const [],
    this.productChipIds = const [],
    this.createdFrom,
    this.createdTo,
  });

  /// Creates a copy of this filter object with the given fields replaced with the new values.
  RequestFilterModel copyWith({
    List<int>? bpIds,
    List<String>? levels,
    List<String>? statuses,
    List<int>? statusIds,
    List<String>? situations,
    List<int>? salesRepIds,
    List<int>? userIds,
    List<int>? requestTypeIds,
    List<int>? categoryIds,
    List<int>? productChipIds,
    DateTime? createdFrom,
    DateTime? createdTo,
    bool clearCreatedFrom = false,
    bool clearCreatedTo = false,
    bool clearCreatedRange = false,
  }) {
    return RequestFilterModel(
      bpIds: bpIds ?? this.bpIds,
      levels: levels ?? this.levels,
      statuses: statuses ?? this.statuses,
      statusIds: statusIds ?? this.statusIds,
      situations: situations ?? this.situations,
      salesRepIds: salesRepIds ?? this.salesRepIds,
      userIds: userIds ?? this.userIds,
      requestTypeIds: requestTypeIds ?? this.requestTypeIds,
      categoryIds: categoryIds ?? this.categoryIds,
      productChipIds: productChipIds ?? this.productChipIds,
      createdFrom: (clearCreatedRange || clearCreatedFrom)
          ? null
          : (createdFrom ?? this.createdFrom),
      createdTo: (clearCreatedRange || clearCreatedTo)
          ? null
          : (createdTo ?? this.createdTo),
    );
  }

  /// Calculates the number of active filters.
  int get activeFilterCount {
    int count = 0;
    if (bpIds.isNotEmpty) count++;
    if (levels.isNotEmpty) count++;
    if (statuses.isNotEmpty || statusIds.isNotEmpty) count++;
    if (situations.isNotEmpty) count++;
    if (salesRepIds.isNotEmpty) count++;
    if (userIds.isNotEmpty) count++;
    if (requestTypeIds.isNotEmpty) count++;
    if (categoryIds.isNotEmpty) count++;
    if (productChipIds.isNotEmpty) count++;
    if (createdFrom != null || createdTo != null) count++;
    return count;
  }
}

/// Enum para identificar los tipos de filtro activos.
enum ActiveFilterType { year, bp, level, status, situation, salesRep, user, search, productChip, dateRange }

/// A reusable modal dialog for filtering requests.
class RequestFilterModal extends StatefulWidget {
  final RequestFilterModel initialFilter;
  final List<Map<String, dynamic>> bPartners;
  final List<Map<String, dynamic>> allBPartners;
  final List<dynamic> users;
  final List<Map<String, dynamic>> requests;
  final Map<String, int> statusIdMap;

  const RequestFilterModal({super.key, required this.initialFilter, required this.bPartners, required this.allBPartners, required this.users, required this.requests, required this.statusIdMap});

  @override
  State<RequestFilterModal> createState() => _RequestFilterModalState();
}

class _RequestFilterModalState extends State<RequestFilterModal> {
  late RequestFilterModel _tempFilter;
  bool _isLoadingMetadata = false;
  List<Map<String, dynamic>> _bPartners = [];
  List<dynamic> _users = [];

  @override
  void initState() {
    super.initState();
    _tempFilter = widget.initialFilter.copyWith();
    _bPartners = widget.bPartners;
    _users = widget.users;
    
    _loadMissingMetadata();
  }

  Future<void> _loadMissingMetadata() async {
    // Si ya estamos cargando globalmente, esperamos
    if (!GlobalCache.isDataLoaded) {
      setState(() => _isLoadingMetadata = true);
      await GlobalCache.syncData();
      if (mounted) {
        setState(() {
          _bPartners = GlobalCache.bPartners;
          _users = GlobalCache.users;
          _isLoadingMetadata = false;
        });
      }
      return;
    }

    bool needsBPs = _bPartners.isEmpty;
    bool needsUsers = _users.isEmpty;
    bool needsTypes = GlobalCache.requestTypes.isEmpty;
    bool needsCats = GlobalCache.categories.isEmpty;
    bool needsGroups = GlobalCache.groups.isEmpty;

    if (needsBPs || needsUsers || needsTypes || needsCats || needsGroups) {
      setState(() => _isLoadingMetadata = true);
      try {
        final logic = ProjectsLogic();
        await Future.wait([
          if (needsBPs)
            logic.fetchBPartners().then((val) {
              if (mounted) setState(() => _bPartners = List<Map<String, dynamic>>.from(val));
            }),
          if (needsUsers)
            logic.fetchUsers().then((val) {
              if (mounted) setState(() => _users = val);
            }),
          if (needsTypes)
            fetchRequestTypes().then((val) => GlobalCache.requestTypes = val),
          if (needsCats)
            fetchCategories().then((val) {
              GlobalCache.rawCategories = val;
              GlobalCache.categories = {for (var c in val) c['Name'].toString().trim(): c['id'] as int};
            }),
          if (needsGroups)
            fetchGroups().then((val) => GlobalCache.groups = val),
        ]);
      } catch (e) {
        // Ignore error
      }
      if (mounted) setState(() => _isLoadingMetadata = false);
    }
  }

  List<MapEntry<String, int>> _getFilteredStatusesForModal() {
    Set<int> targetCategories = {};
    for (int reqTypeId in _tempFilter.requestTypeIds) {
      int? catId = GlobalCache.requestTypeCategoryMap[reqTypeId];
      if (catId != null) {
        targetCategories.add(catId);
      }
    }

    return widget.statusIdMap.entries.where((e) {
      if (targetCategories.isEmpty) return true;
      
      int? statusCat = GlobalCache.statusCategoryMap[e.value];
      if (statusCat == null) return true;
      
      return targetCategories.contains(statusCat);
    }).toList();
  }

  Future<void> _openMultiSelectSearchModal({
    required String title, 
    required List<dynamic> items, 
    required List<String> currentValues, 
    required String Function(dynamic) getTitle, 
    String? Function(dynamic)? getSubtitle, 
    required String Function(dynamic) getValue, 
    String? Function(dynamic)? getGroupTab,
    required void Function(List<String>) onSelected
  }) async {
    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) => MultiSelectSearchDialog(
        title: title, 
        items: items, 
        initialSelectedValues: currentValues, 
        getTitle: getTitle, 
        getSubtitle: getSubtitle, 
        getValue: getValue,
        getGroupTab: getGroupTab,
      ),
    );
    if (result != null) {
      onSelected(result);
    }
  }

  Widget _buildMultiSearchableField({required String label, required String hintText, required List<String> values, required bool isLoading, required bool isDisabled, required VoidCallback onTap}) {
    String displayText;
    if (values.isEmpty) {
      displayText = hintText;
    } else if (values.length == 1) {
      displayText = values.first;
    } else {
      displayText = '${values.length} seleccionados';
    }

    return InkWell(
      onTap: (isLoading || isDisabled) ? null : onTap,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          floatingLabelBehavior: FloatingLabelBehavior.always,
          suffixIcon: isLoading ? Transform.scale(scale: 0.5, child: const CircularProgressIndicator(strokeWidth: 3)) : const Icon(Icons.search),
        ),
        isEmpty: values.isEmpty,
        child: Text(
          displayText,
          style: TextStyle(fontSize: 16, color: (isLoading || isDisabled || values.isEmpty) ? Colors.grey[600] : Theme.of(context).colorScheme.onSurface),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _buildDateField({
    required String label,
    required DateTime? date,
    required VoidCallback onTap,
    required VoidCallback onClear,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateStr = date != null
        ? '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}'
        : '';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: date != null ? colorScheme.primary : colorScheme.outline.withOpacity(0.4),
            width: date != null ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.event_outlined,
              size: 18,
              color: date != null ? colorScheme.primary : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: date != null ? colorScheme.primary : colorScheme.onSurfaceVariant,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateStr.isNotEmpty ? dateStr : 'dd/mm/aaaa',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: date != null ? FontWeight.bold : FontWeight.normal,
                      color: date != null ? colorScheme.onSurface : colorScheme.outline,
                      height: 1.1,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (date != null)
              InkWell(
                onTap: onClear,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: Icon(
                    Icons.close,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateRangeSection() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasActiveDates = _tempFilter.createdFrom != null || _tempFilter.createdTo != null;

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: hasActiveDates 
            ? colorScheme.primaryContainer.withOpacity(0.12)
            : colorScheme.surfaceContainerHighest.withOpacity(0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasActiveDates 
              ? colorScheme.primary.withOpacity(0.4)
              : colorScheme.outlineVariant.withOpacity(0.6),
          width: hasActiveDates ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.calendar_today_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Fecha de Creación de Solicitudes',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Filtra los tickets por el día en que fueron creados en el sistema',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasActiveDates)
                TextButton.icon(
                  icon: const Icon(Icons.clear, size: 14),
                  label: const Text('Limpiar', style: TextStyle(fontSize: 11)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    visualDensity: VisualDensity.compact,
                    foregroundColor: colorScheme.error,
                  ),
                  onPressed: () {
                    setState(() {
                      _tempFilter = _tempFilter.copyWith(
                        clearCreatedFrom: true,
                        clearCreatedTo: true,
                      );
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildDateField(
                  label: 'Creado Desde',
                  date: _tempFilter.createdFrom,
                  onTap: _pickCreatedFrom,
                  onClear: () => setState(() => _tempFilter = _tempFilter.copyWith(clearCreatedFrom: true)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildDateField(
                  label: 'Creado Hasta',
                  date: _tempFilter.createdTo,
                  onTap: _pickCreatedTo,
                  onClear: () => setState(() => _tempFilter = _tempFilter.copyWith(clearCreatedTo: true)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickCreatedFrom() async {
    final now = DateTime.now();
    final initial = _tempFilter.createdFrom ?? (_tempFilter.createdTo ?? now);
    final last = _tempFilter.createdTo ?? DateTime(2101);
    final initialSafe = initial.isAfter(last) ? last : initial;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialSafe,
      firstDate: DateTime(2000),
      lastDate: last,
      cancelText: 'CANCELAR',
      confirmText: 'ACEPTAR',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _tempFilter = _tempFilter.copyWith(createdFrom: picked);
      });
    }
  }

  Future<void> _pickCreatedTo() async {
    final now = DateTime.now();
    final first = _tempFilter.createdFrom ?? DateTime(2000);
    final initial = _tempFilter.createdTo ?? (_tempFilter.createdFrom ?? now);
    final initialSafe = initial.isBefore(first) ? first : initial;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialSafe,
      firstDate: first,
      lastDate: DateTime(2101),
      cancelText: 'CANCELAR',
      confirmText: 'ACEPTAR',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _tempFilter = _tempFilter.copyWith(createdTo: picked);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    List<dynamic> modalUsers = _users;
    if (_tempFilter.bpIds.isNotEmpty) {
      final selectedBpIds = _tempFilter.bpIds.toSet();
      
      modalUsers = _users.where((u) {
        final userBpData = u['C_BPartner_ID'];
        final userBpId = (userBpData is Map)
            ? (userBpData['id'] as num?)?.toInt()
            : (userBpData is num ? userBpData.toInt() : null);
        return userBpId != null && selectedBpIds.contains(userBpId);
      }).toList();
    }

    return CustomModal(
      titleWidget: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(AppLocale.filterRequests.getString(context), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.info_outline, color: Colors.blue, size: 22),
            tooltip: '¿Cómo funcionan estos filtros?',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => CustomModal(
                  title: 'Interacción de Filtros',
                  width: 450,
                  content: const Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Algunos filtros dependen de otros para mostrar resultados precisos:'),
                      SizedBox(height: 12),
                      Text('• Tercero → Usuarios:\n  Seleccionado: Muestra solo los usuarios de ese tercero.\n  Sin seleccionar: Muestra a todos los usuarios.'),
                      SizedBox(height: 12),
                      Text('• Tercero → Fichas de Producto:\n  Seleccionado: Muestra las fichas asociadas al tercero.\n  Sin seleccionar: Si eres administrador, esta opción se desactiva hasta elegir un tercero. Para otros roles, muestra sus fichas.'),
                      SizedBox(height: 12),
                      Text('• Tipo de Solicitud → Estado:\n  Seleccionado: Muestra solo los estados válidos para esa solicitud.\n  Sin seleccionar: Muestra todos los estados disponibles agrupados por categoría.'),
                      SizedBox(height: 12),
                      Text('• Fecha de creación:\n  Permite filtrar solicitudes creadas dentro de un rango de fechas específico (Desde / Hasta).'),
                    ],
                  ),
                  actions: [
                    CustomButton(text: AppLocale.gotIt.getString(context), onPressed: () => Navigator.pop(context)),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      width: 500,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (AccessControl.isAdmin) ...[
              _buildMultiSearchableField(
                label: AppLocale.partnerLabel.getString(context),
                hintText: _bPartners.isEmpty ? AppLocale.loadingPartners.getString(context) : AppLocale.allPartners.getString(context),
                values: _bPartners
                    .where((bp) => _tempFilter.bpIds.contains((bp['id'] as num?)?.toInt()))
                    .map((bp) => (bp['Name'] ?? '').toString())
                    .toList(),
                isLoading: _isLoadingMetadata && _bPartners.isEmpty,
                isDisabled: false,
                onTap: () => _openMultiSelectSearchModal(
                  title: AppLocale.partnerLabel.getString(context),
                  items: _bPartners,
                  currentValues: _tempFilter.bpIds.map((id) => id.toString()).toList(),
                  getTitle: (item) => (item['Name'] ?? '').toString(),
                  getValue: (item) => (item['id'] as num).toInt().toString(),
                  onSelected: (vals) => setState(() => _tempFilter = _tempFilter.copyWith(
                    bpIds: vals.map((v) => int.parse(v)).toList()
                  )),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (AccessControl.isAdmin || !AccessControl.isSupport) ...[
              Row(
                children: [
                  Expanded(
                    child: _buildMultiSearchableField(
                      label: AppLocale.commercialRep.getString(context),
                      hintText: AppLocale.allGenderNeutral.getString(context),
                      values: GlobalCache.salesReps
                          .where((rep) => _tempFilter.salesRepIds.contains(((rep['AD_User_ID'] ?? rep['id']) as num?)?.toInt()))
                          .map((rep) => (rep['Name'] ?? '').toString())
                          .toList(),
                      isLoading: false,
                      isDisabled: false,
                      onTap: () => _openMultiSelectSearchModal(
                        title: AppLocale.salesRepresentative.getString(context),
                        items: GlobalCache.salesReps,
                        currentValues: _tempFilter.salesRepIds.map((id) => id.toString()).toList(),
                        getTitle: (item) => (item['Name'] ?? '').toString(),
                        getValue: (item) => ((item['AD_User_ID'] ?? item['id']) as num).toInt().toString(),
                        onSelected: (vals) => setState(() => _tempFilter = _tempFilter.copyWith(
                          salesRepIds: vals.map((v) => int.parse(v)).toList()
                        )),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildMultiSearchableField(
                      label: AppLocale.user.getString(context),
                      hintText: _users.isEmpty ? AppLocale.loading.getString(context) : AppLocale.allGenderNeutral.getString(context),
                      values: modalUsers
                          .where((u) => _tempFilter.userIds.contains(((u['AD_User_ID'] ?? u['id']) as num?)?.toInt()))
                          .map((u) => (u['Name'] ?? '').toString())
                          .toList(),
                      isLoading: _isLoadingMetadata && _users.isEmpty,
                      isDisabled: false,
                      onTap: () => _openMultiSelectSearchModal(
                        title: AppLocale.user.getString(context),
                        items: modalUsers,
                        currentValues: _tempFilter.userIds.map((id) => id.toString()).toList(),
                        getTitle: (item) => (item['Name'] ?? '').toString(),
                        getValue: (item) => ((item['AD_User_ID'] ?? item['id']) as num).toInt().toString(),
                        onSelected: (vals) => setState(() => _tempFilter = _tempFilter.copyWith(
                          userIds: vals.map((v) => int.parse(v)).toList()
                        )),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            Row(
              children: [
                if (AccessControl.isAdmin) ...[
                  Expanded(
                    child: _buildMultiSearchableField(
                      label: AppLocale.requestType.getString(context),
                      hintText: AppLocale.allGenderNeutral.getString(context),
                      values: GlobalCache.requestTypes.entries
                          .where((e) => _tempFilter.requestTypeIds.contains(e.value))
                          .map((e) => e.key)
                          .toList(),
                      isLoading: _isLoadingMetadata,
                      isDisabled: false,
                      onTap: () => _openMultiSelectSearchModal(
                        title: AppLocale.requestType.getString(context),
                        items: GlobalCache.requestTypes.entries.toList(),
                        currentValues: _tempFilter.requestTypeIds.map((id) => id.toString()).toList(),
                        getTitle: (item) => (item as MapEntry<String, int>).key,
                        getValue: (item) => (item as MapEntry<String, int>).value.toString(),
                        onSelected: (vals) => setState(() => _tempFilter = _tempFilter.copyWith(
                          requestTypeIds: vals.map((v) => int.parse(v)).toList()
                        )),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                ],
                Expanded(
                  child: _buildMultiSearchableField(
                    label: AppLocale.category.getString(context),
                    hintText: AppLocale.allGenderNeutral.getString(context),
                    values: GlobalCache.rawCategories
                        .where((c) => c['showinprimhub'] == true)
                        .where((c) => _tempFilter.categoryIds.contains((c['id'] as num?)?.toInt()))
                        .map((c) => (c['Name'] ?? '').toString())
                        .toList(),
                    isLoading: _isLoadingMetadata,
                    isDisabled: false,
                    onTap: () => _openMultiSelectSearchModal(
                      title: AppLocale.category.getString(context),
                      items: GlobalCache.rawCategories.where((c) => c['showinprimhub'] == true).toList(),
                      currentValues: _tempFilter.categoryIds.map((id) => id.toString()).toList(),
                      getTitle: (item) => (item['Name'] ?? '').toString(),
                      getValue: (item) => ((item['id'] as num?)?.toInt()).toString(),
                      onSelected: (vals) => setState(() => _tempFilter = _tempFilter.copyWith(
                        categoryIds: vals.map((v) => int.parse(v)).toList()
                      )),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildMultiSearchableField(
                    label: AppLocale.status.getString(context),
                    hintText: AppLocale.allGenderNeutral.getString(context),
                    values: widget.statusIdMap.entries
                        .where((e) => _tempFilter.statusIds.contains(e.value))
                        .map((e) {
                          final clean = cleanStatusName(e.key);
                          final catId = GlobalCache.statusCategoryMap[e.value];
                          final catName = catId != null ? GlobalCache.statusCategoryNameMap[catId] : null;
                          return (catName != null && catName.isNotEmpty) ? '$clean ($catName)' : clean;
                        })
                        .toList(),
                    isLoading: _isLoadingMetadata && widget.statusIdMap.isEmpty,
                    isDisabled: false,
                    onTap: () => _openMultiSelectSearchModal(
                      title: AppLocale.status.getString(context),
                      items: _getFilteredStatusesForModal(),
                      currentValues: _tempFilter.statusIds.map((id) => id.toString()).toList(),
                      getTitle: (item) => cleanStatusName((item as MapEntry<String, int>).key),
                      getValue: (item) => (item as MapEntry<String, int>).value.toString(),
                      getGroupTab: (item) {
                        int statusId = (item as MapEntry<String, int>).value;
                        int? statusCat = GlobalCache.statusCategoryMap[statusId];
                        if (statusCat == null) return 'Otros';
                        return GlobalCache.statusCategoryNameMap[statusCat] ?? 'Otros';
                      },
                      onSelected: (vals) => setState(() => _tempFilter = _tempFilter.copyWith(
                        statusIds: vals.map((v) => int.parse(v)).toList()
                      )),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildMultiSearchableField(
              label: AppLocale.priority.getString(context),
              hintText: AppLocale.allGenderNeutral.getString(context),
              values: _tempFilter.levels,
              isLoading: false,
              isDisabled: false,
              onTap: () => _openMultiSelectSearchModal(
                title: AppLocale.priority.getString(context),
                items: ['Urgente', 'Alta', 'Media', 'Baja', 'Muy baja'],
                currentValues: _tempFilter.levels,
                getTitle: (item) => item.toString(),
                getValue: (item) => item.toString(),
                onSelected: (vals) => setState(() => _tempFilter = _tempFilter.copyWith(levels: vals)),
              ),
            ),
            const SizedBox(height: 16),
            _buildMultiSearchableField(
              label: AppLocale.productChip.getString(context),
              hintText: (!AccessControl.isAdmin) ? AppLocale.allSheets.getString(context) : (_tempFilter.bpIds.isEmpty ? AppLocale.selectBPartnerFirst.getString(context) : AppLocale.allSheets.getString(context)),
              values: GlobalCache.productChips
                  .where((c) => _tempFilter.productChipIds.contains((c['id'] as num?)?.toInt()))
                  .map((c) => (c['Description'] ?? 'Ficha ${c['id']}').toString())
                  .toList(),
              isLoading: false,
              isDisabled: AccessControl.isAdmin && _tempFilter.bpIds.isEmpty,
              onTap: () {
                if (AccessControl.isAdmin && _tempFilter.bpIds.isEmpty) {
                  ToastMessage.show(
                    context: context,
                    message: 'Debe seleccionar al menos un Tercero primero',
                    type: ToastType.warning,
                  );
                  return;
                }

                // Filtrar fichas según los terceros seleccionados en el filtro o por el usuario
                List<Map<String, dynamic>> filteredChips = GlobalCache.productChips.where((chip) {
                  final isActive = chip['IsActive'];
                  if (isActive == false || isActive == 'N') return false;

                  final rawBp = chip['C_BPartner_ID'];
                  final chipBpId = rawBp is Map ? (rawBp['id'] as num?)?.toInt() : (rawBp as num?)?.toInt();
                  if (AccessControl.isAdmin) {
                    return _tempFilter.bpIds.contains(chipBpId);
                  } else {
                    return chipBpId == User.cBPartnerID;
                  }
                }).toList();

                _openMultiSelectSearchModal(
                  title: AppLocale.productChip.getString(context),
                  items: filteredChips,
                  currentValues: _tempFilter.productChipIds.map((id) => id.toString()).toList(),
                  getTitle: (item) => (item['Description'] ?? 'Ficha ${item['id']}').toString(),
                  getSubtitle: (item) {
                    final rawBp = item['C_BPartner_ID'];
                    final chipBpId = rawBp is Map ? (rawBp['id'] as num?)?.toInt() : (rawBp as num?)?.toInt();
                    
                    final bpInfo = GlobalCache.allBPartners.firstWhere(
                      (bp) => bp['id'] == chipBpId,
                      orElse: () => <String, dynamic>{},
                    );
                    final bpName = bpInfo.isNotEmpty ? (bpInfo['Name'] ?? 'ID $chipBpId') : 'ID $chipBpId';
                    
                    return "Tercero: $bpName";
                  },
                  getValue: (item) => (item['id'] as num).toInt().toString(),
                  onSelected: (vals) {
                    final newIds = vals.map((v) => int.parse(v)).toList();
                    setState(() => _tempFilter = _tempFilter.copyWith(
                      productChipIds: newIds
                    ));
                  },
                );
              },
            ),
            if (AccessControl.isAdmin) _buildDateRangeSection(),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, null), child: Text(AppLocale.cancel.getString(context))),
        CustomButton(text: AppLocale.applyFilters.getString(context), onPressed: () {
          Navigator.pop(context, _tempFilter);
        }),
      ],
    );
  }
}

/// A helper dialog for multi-selection with a search bar.
class MultiSelectSearchDialog extends StatefulWidget {
  final String title;
  final List<dynamic> items;
  final List<String> initialSelectedValues;
  final String Function(dynamic) getTitle;
  final String? Function(dynamic)? getSubtitle;
  final String Function(dynamic) getValue;
  final String? Function(dynamic)? getGroupTab;

  const MultiSelectSearchDialog({
    super.key, 
    required this.title, 
    required this.items, 
    required this.initialSelectedValues, 
    required this.getTitle, 
    this.getSubtitle, 
    required this.getValue,
    this.getGroupTab,
  });

  @override
  State<MultiSelectSearchDialog> createState() => _MultiSelectSearchDialogState();
}

class _MultiSelectSearchDialogState extends State<MultiSelectSearchDialog> {
  late Set<String> _tempSelectedValues;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    // Normalize initial selected values for robust comparison
    _tempSelectedValues = Set.from(widget.initialSelectedValues.map((s) => s.toLowerCase().trim()));
  }

  @override
  Widget build(BuildContext context) {
    final filteredItems = widget.items.where((item) {
      return widget.getTitle(item).toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    Map<String, List<dynamic>>? groupedItems;
    List<String> tabs = [];
    if (widget.getGroupTab != null) {
      groupedItems = {};
      for (var item in filteredItems) {
        final group = widget.getGroupTab!(item) ?? 'Otros';
        groupedItems.putIfAbsent(group, () => []).add(item);
      }
      tabs = groupedItems.keys.toList()..sort();
    }

    Widget buildList(List<dynamic> itemsToDisplay) {
      return ListView.separated(
        itemCount: itemsToDisplay.length,
        separatorBuilder: (context, index) => const Divider(height: 1, color: Colors.grey, thickness: 0.3),
        itemBuilder: (context, index) {
          final item = itemsToDisplay[index];
          final itemValue = widget.getValue(item).toLowerCase().trim();
          final isSelected = _tempSelectedValues.contains(itemValue);

          return CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(widget.getTitle(item), style: const TextStyle(fontSize: 14)),
            subtitle: widget.getSubtitle != null && widget.getSubtitle!(item) != null 
                ? Text(widget.getSubtitle!(item)!, style: const TextStyle(fontSize: 12, color: Colors.grey)) 
                : null,
            value: isSelected,
            onChanged: (bool? selected) => setState(() => selected == true ? _tempSelectedValues.add(itemValue) : _tempSelectedValues.remove(itemValue)),
          );
        },
      );
    }

    Widget listWidget;
    if (groupedItems != null && tabs.length > 1) {
      listWidget = DefaultTabController(
        length: tabs.length,
        child: Column(
          children: [
            TabBar(
              isScrollable: true,
              labelColor: Theme.of(context).colorScheme.primary,
              unselectedLabelColor: Colors.grey,
              tabAlignment: TabAlignment.start,
              tabs: tabs.map((t) => Tab(text: t)).toList(),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: TabBarView(
                children: tabs.map((t) => buildList(groupedItems![t]!)).toList(),
              ),
            ),
          ],
        ),
      );
    } else {
      listWidget = buildList(filteredItems);
    }

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Container(
        width: 500, // Widened slightly to accommodate tabs
        height: MediaQuery.of(context).size.height * 0.7,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Seleccionar ${widget.title}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w400)),
            const SizedBox(height: 16),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.filter_list, color: Colors.grey),
                hintText: 'Filtrar...',
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.grey)),
                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.blue)),
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
            const SizedBox(height: 16),
            Expanded(child: listWidget),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => Navigator.of(context).pop(null), child: Text(AppLocale.cancel.getString(context))),
                const SizedBox(width: 8),
                CustomButton(text: 'Aplicar', onPressed: () => Navigator.of(context).pop(_tempSelectedValues.toList())),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

