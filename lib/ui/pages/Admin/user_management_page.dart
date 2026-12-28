import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:primhub/ui/Shared_Custom/custom_button.dart';
import 'package:primhub/ui/Shared_Custom/custom_modal.dart';
import 'package:primhub/ui/Shared_Custom/custom_inputs.dart';
import 'package:primhub/ui/Shared_Custom/custom_toast.dart';
import 'package:primhub/ui/pages/Admin/user_management_logic.dart';
import 'package:primhub/ui/Shared_Custom/searchable_dropdown.dart';
import 'package:primhub/ui/pages/Admin/widgets/team_modal.dart';
import 'package:primhub/ui/pages/Admin/widgets/user_modal.dart';
import 'package:primhub/ui/pages/Admin/widgets/bpartner_flow_modal.dart';
import 'package:primhub/ui/pages/Admin/widgets/user_check_modal.dart';
import 'package:primhub/api/token.dart';
import 'package:primhub/api/session_manager.dart';
import 'package:primhub/ui/widgets/custom_drawer.dart';

class UserManagementPage extends StatefulWidget {
  const UserManagementPage({super.key});

  @override
  State<UserManagementPage> createState() => _UserManagementPageState();
}

class _UserManagementPageState extends State<UserManagementPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late TextEditingController _searchController;
  late TextEditingController _teamSearchController;
  late TextEditingController _bPartnerSearchController;
  bool _isLoading = true;
  
  List<Map<String, dynamic>> _allUsers = [];
  Map<int, String> _roles = {};
  Map<int, String> _primhubRoles = {};
  List<Map<String, dynamic>> _bPartners = [];
  List<Map<String, dynamic>> _teams = []; // BPartner -> Users

  // Filters for Users Tab
  String _userSearchQuery = '';
  int? _filterRoleId;
  int? _filterBPartnerId;
  bool _filterClient = false;
  bool _filterSalesRep = false;
  bool _filterEmployee = false;
  bool _filterVendor = false;
  bool _filterNoValidRole = false;
  bool _filterActivePrimhubUsers = true;

  // Filters for Teams Tab
  String _teamSearchQuery = '';
  bool _filterOnlyMyTeams = false;
  final Map<int, GlobalKey> _teamKeys = {};
  final Map<int, ExpansionTileController> _teamTileControllers = {};

  bool _isCurrentUserInTeam(Map<String, dynamic> team) {
    final currentUserId = User.userID;
    if (currentUserId == null) return false;
    final users = (team['Users'] as List<dynamic>?) ?? const [];
    return users.any(
      (u) => ((u['AD_User_ID'] ?? u['id']) as num?)?.toInt() == currentUserId,
    );
  }

  // Filters for BPartners Tab
  String _bPartnerSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _searchController = TextEditingController();
    _teamSearchController = TextEditingController();
    _bPartnerSearchController = TextEditingController();
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _teamSearchController.dispose();
    _bPartnerSearchController.dispose();
    super.dispose();
  }



  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final data = await UserManagementLogic.fetchFullUsersAndTeams();
    if (mounted) {
      setState(() {
        _allUsers = List<Map<String, dynamic>>.from(data['users'] ?? []);
        _roles = Map<int, String>.from(data['roles'] ?? {});
        _primhubRoles = Map<int, String>.from(data['primhubRoles'] ?? {});
        _bPartners = List<Map<String, dynamic>>.from(data['bPartners'] ?? []);
        _teams = List<Map<String, dynamic>>.from(data['teams'] ?? []);
        _isLoading = false;
      });
    }
  }

  void _showUserCheckModal() {
    showDialog(
      context: context,
      builder: (context) {
        return UserCheckModal(
          onProceedToCreate: (query) {
            _showUserModal(null, initialSearch: query);
          },
          onSelectExistingUser: (user) {
            _openExistingUserFromCheck(user);
          },
        );
      },
    );
  }

  void _openExistingUserFromCheck(Map<String, dynamic> rawUser) async {
    final int? userId = ((rawUser['AD_User_ID'] ?? rawUser['id']) as num?)?.toInt();
    if (userId == null) {
      _showUserModal(rawUser);
      return;
    }

    // Buscar primero en la lista en memoria (_allUsers) que ya tiene RolesDetails, Company, etc.
    final existingInList = _allUsers.cast<Map<String, dynamic>?>().firstWhere(
      (u) => (u?['AD_User_ID'] as num?)?.toInt() == userId,
      orElse: () => null,
    );

    if (existingInList != null) {
      _showUserModal(existingInList);
      return;
    }

    // Si no está en _allUsers (por ejemplo si estaba inactivo o no cargado en la vista inicial),
    // consultamos el usuario con sus roles asociados desde el backend
    final fullUser = await UserManagementLogic.fetchUserForEditing(userId);
    if (!mounted) return;
    _showUserModal(fullUser ?? rawUser);
  }

  void _showUserModal(Map<String, dynamic>? user, {String? initialSearch, int? initialBPartnerId}) {
    showDialog(
      context: context,
      builder: (context) {
        return UserModal(
          user: user,
          initialSearch: initialSearch,
          initialBPartnerId: initialBPartnerId,
          bPartners: _bPartners,
          roles: _primhubRoles,
          allRoles: _roles,
          onSuccess: _loadData,
        );
      }
    );
  }

  void _showResetPasswordModal(Map<String, dynamic> user) {
    final passwordController = TextEditingController();
    final isSelf = user['AD_User_ID'] == User.userID;
    
    String generatePassword() {
      const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#%^&*';
      final r = Random.secure();
      return List.generate(12, (index) => chars[r.nextInt(chars.length)]).join();
    }
    
    passwordController.text = generatePassword();
    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            return CustomModal(
              title: isSelf ? 'Restablecer Mi Contraseña' : 'Restablecer Contraseña',
              width: 500,
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Usuario: ${user['Name']} (${user['EMail']})'),
                  const SizedBox(height: 16),
                  if (isSelf) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.shade700, width: 1),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: Colors.amber.shade800, size: 24),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Aviso: Estás cambiando tu propia contraseña. Al guardar, tu sesión actual se cerrará inmediatamente y serás expulsado del sistema para que inicies sesión con tu nueva contraseña.',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: CustomTextField(
                          label: 'Nueva Contraseña',
                          controller: passwordController,
                          obscureText: false,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.refresh),
                        tooltip: 'Generar nueva',
                        onPressed: () {
                          setState(() {
                            passwordController.text = generatePassword();
                          });
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy),
                        tooltip: 'Copiar',
                        onPressed: () {
                          if (passwordController.text.isNotEmpty) {
                            Clipboard.setData(ClipboardData(text: passwordController.text));
                            ToastMessage.show(context: context, message: 'Contraseña copiada', type: ToastType.success);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                CustomButton(
                  text: 'Cancelar',
                  backgroundColor: Colors.grey,
                  onPressed: isSaving ? null : () => Navigator.of(ctx).pop(),
                ),
                CustomButton(
                  text: isSaving ? 'Guardando...' : (isSelf ? 'Confirmar y Salir' : 'Guardar'),
                  isLoading: isSaving,
                  backgroundColor: isSelf ? Colors.red : Theme.of(context).colorScheme.primary,
                  onPressed: isSaving ? null : () async {
                    if (passwordController.text.trim().isEmpty) {
                      ToastMessage.show(context: context, message: 'La contraseña no puede estar vacía', type: ToastType.warning);
                      return;
                    }

                    final userUuid = user['uuid']?.toString().trim();
                    if (userUuid == null || userUuid.isEmpty) {
                      ToastMessage.show(context: context, message: 'No se encontró el UUID del usuario para actualizar la contraseña', type: ToastType.failure);
                      return;
                    }

                    if (isSelf) {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (confirmCtx) => CustomModal(
                          title: '¡Aviso de Cierre de Sesión!',
                          content: const Text(
                            'Estás a punto de cambiar tu propia contraseña.\n\nSerás expulsado de la sesión inmediatamente y deberás volver a iniciar sesión con tu nueva contraseña.\n\n¿Deseas continuar?',
                            style: TextStyle(fontSize: 14),
                          ),
                          actions: [
                            CustomButton(
                              text: 'Cancelar',
                              backgroundColor: Colors.grey,
                              onPressed: () => Navigator.of(confirmCtx).pop(false),
                            ),
                            CustomButton(
                              text: 'Confirmar y Salir',
                              backgroundColor: Colors.red,
                              onPressed: () => Navigator.of(confirmCtx).pop(true),
                            ),
                          ],
                        ),
                      );
                      if (confirm != true) return;
                    }
                    
                    setState(() => isSaving = true);
                    
                    final success = await UserManagementLogic.resetPassword(
                      uuid: userUuid,
                      newPassword: passwordController.text.trim(),
                    );
                    
                    if (success && mounted) {
                      Navigator.of(ctx).pop();
                      if (isSelf) {
                        SessionManager().showSessionExpiredDialog();
                        return;
                      }
                      ToastMessage.show(context: context, message: 'Contraseña actualizada', type: ToastType.success);
                      _loadData();
                    } else if (mounted) {
                      setState(() => isSaving = false);
                      ToastMessage.show(context: context, message: 'Error al actualizar contraseña', type: ToastType.failure);
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _toggleUserActive(Map<String, dynamic> user, bool isActive) async {
    final userId = user['AD_User_ID']?.toString() ?? user['uuid']?.toString();
    if (userId == null || userId.isEmpty) return;
    
    final isSelf = user['AD_User_ID'] == User.userID;
    
    if (!isActive) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (_) => CustomModal(
          title: isSelf ? '¡PELIGRO: Auto-Inactivación!' : '¿Inactivar Usuario?',
          content: Text(
            isSelf 
                ? 'Estás a punto de inactivarte a TI MISMO (${user['Name']}).\n\n'
                  'Si continúas, perderás tu acceso al sistema INMEDIATAMENTE y serás expulsado de la sesión en Primhub y en iDempiere.\n\n'
                  'ADVERTENCIA: Esta acción NO se puede deshacer desde Primhub.'
                : 'Estás a punto de inactivar a ${user['Name']}. Si continúas, este usuario se inactivará también en iDempiere, perdiendo todo acceso al sistema y desapareciendo de esta lista.\n\n'
                  'ADVERTENCIA: Esta acción NO se puede deshacer desde Primhub.',
            style: const TextStyle(fontSize: 14),
          ),
          actions: [
            CustomButton(
              text: 'Cancelar',
              onPressed: () => Navigator.of(context).pop(false),
            ),
            CustomButton(
              text: 'Inactivar',
              backgroundColor: Colors.red,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }
    
    final success = await UserManagementLogic.toggleUserActiveStatus(userId, isActive);
    if (success) {
      if (isSelf && !isActive) {
        if (mounted) SessionManager().showSessionExpiredDialog();
        return;
      }
      
      if (mounted) ToastMessage.show(context: context, message: 'Estado del usuario actualizado exitosamente', type: ToastType.success);
      _loadData();
    } else {
      if (mounted) ToastMessage.show(context: context, message: 'Error al actualizar el estado', type: ToastType.failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isMobile = MediaQuery.sizeOf(context).width < 700;

    return Scaffold(
      drawer: const CustomDrawer(currentRoute: '/admin/users'),
      appBar: AppBar(
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu_rounded),
            tooltip: 'Menú principal',
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        title: const Text(
          'Gestión de Usuarios y Terceros',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refrescar datos',
            onPressed: _loadData,
          ),
          if (!isMobile) const SizedBox(width: 16),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: [
            Tab(
              icon: const Icon(Icons.groups),
              text: isMobile ? 'Usuarios' : 'Usuarios de Primhub',
            ),
            Tab(
              icon: const Icon(Icons.account_tree),
              text: isMobile ? 'Equipos' : 'Equipos Asignados a Terceros',
            ),
            Tab(
              icon: const Icon(Icons.business),
              text: isMobile ? 'Terceros' : 'Directorio de Terceros',
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildUsersTab(isMobile),
                _buildTeamsTab(isMobile),
                _buildBPartnersTab(isMobile),
              ],
            ),
    );
  }

  // --- TAB 1: Usuarios ---

  Widget _buildUsersTab(bool isMobile) {
    // Filtrar usuarios
    final filteredUsers = _allUsers.where((u) {
      if (_userSearchQuery.isNotEmpty) {
        final query = _userSearchQuery.toLowerCase();
        if (!(u['Name']?.toString().toLowerCase().contains(query) ?? false) &&
            !(u['EMail']?.toString().toLowerCase().contains(query) ?? false)) {
          return false;
        }
      }
      
      if (_filterRoleId != null) {
        final roles = u['RoleIds'] as List<int>? ?? [];
        if (!roles.contains(_filterRoleId)) return false;
      }
      
      if (_filterBPartnerId != null) {
        if (u['C_BPartner_ID'] != _filterBPartnerId) return false;
      }
      
      if (_filterClient && !(u['IsCustomer'] == true)) return false;
      if (_filterSalesRep && !(u['IsSalesRep'] == true)) return false;
      if (_filterEmployee && !(u['IsEmployee'] == true)) return false;
      if (_filterVendor && !(u['IsVendor'] == true)) return false;
      
      if (_filterActivePrimhubUsers) {
        if (u['IsActive'] != true || u['HasValidRole'] != true) return false;
      } else {
        if (_filterNoValidRole && (u['HasValidRole'] == true || u['IsActive'] == false)) return false;
      }
      
      return true;
    }).toList();

    return Column(
      children: [
        _buildUserFilters(isMobile),
        Expanded(
          child: filteredUsers.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Text(
                      'No se encontraron usuarios con los filtros seleccionados.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
                )
              : isMobile
                  ? ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      itemCount: filteredUsers.length,
                      itemBuilder: (context, index) => _buildMobileUserCard(filteredUsers[index]),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          scrollDirection: Axis.vertical,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minWidth: constraints.maxWidth),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).cardColor,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.grey.shade400, width: 1),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.05),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      )
                                    ],
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: DataTable(
                                    showCheckboxColumn: false,
                                    headingTextStyle: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                                    headingRowColor: WidgetStateProperty.all(Theme.of(context).primaryColor.withOpacity(0.08)),
                                    dataRowColor: WidgetStateProperty.resolveWith((states) {
                                      if (states.contains(WidgetState.hovered)) {
                                        return Theme.of(context).primaryColor.withOpacity(0.15); // Sombreado mucho más fuerte
                                      }
                                      return null;
                                    }),
                                    border: TableBorder(
                                      verticalInside: BorderSide(color: Colors.grey.shade400, width: 1),
                                      horizontalInside: BorderSide(color: Colors.grey.shade400, width: 1),
                                    ),
                                    dataRowMaxHeight: double.infinity,
                                    dataRowMinHeight: 60,
                                    columns: const [
                                      DataColumn(label: Expanded(child: Center(child: Text('Inactivar usuario')))),
                                      DataColumn(label: Expanded(child: Center(child: Text('Usuario')))),
                                      DataColumn(label: Expanded(child: Center(child: Text('Correo')))),
                                      DataColumn(label: Expanded(child: Center(child: Text('Tercero')))),
                                      DataColumn(label: Expanded(child: Center(child: Text('Rol Actual')))),
                                      DataColumn(label: Expanded(child: Center(child: Text('Contraseña')))),
                                      DataColumn(label: Expanded(child: Center(child: Text('Acciones')))),
                                    ],
                                    rows: filteredUsers.map((u) {
                                      final isActive = u['IsActive'] == true;
                                      return DataRow(
                                        onSelectChanged: (selected) => _showUserModal(u),
                                        cells: [
                                          DataCell(Align(
                                            alignment: Alignment.center,
                                            child: (u['Name'] == 'SuperUser' || u['AD_User_ID'] == 100)
                                                ? const Tooltip(
                                                    message: 'El usuario administrador por defecto no puede ser inactivado',
                                                    child: Icon(Icons.shield, color: Colors.grey),
                                                  )
                                                : isActive
                                                    ? CustomButton(
                                                        text: 'Inactivar',
                                                        backgroundColor: Colors.red,
                                                        onPressed: () => _toggleUserActive(u, false),
                                                      )
                                                    : CustomButton(
                                                        text: 'Activar',
                                                        backgroundColor: Colors.green,
                                                        onPressed: () => _toggleUserActive(u, true),
                                                      ),
                                          )),
                                          DataCell(Align(alignment: Alignment.center, child: Text(u['Name'] ?? ''))),
                                          DataCell(Align(alignment: Alignment.center, child: Text(u['EMail'] ?? ''))),
                                          DataCell(Align(alignment: Alignment.center, child: Text(u['Company'] ?? ''))),
                                          DataCell(
                                            Align(
                                              alignment: Alignment.center,
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(vertical: 8.0),
                                                child: SizedBox(
                                                  width: 300,
                                                  child: Wrap(
                                                    spacing: 6,
                                                    runSpacing: 6,
                                                    children: _buildRoleBadges(u),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          DataCell(Align(
                                            alignment: Alignment.center,
                                            child: Tooltip(
                                              message: 'Restablecer Contraseña',
                                              child: IconButton(
                                                icon: const Icon(Icons.lock_reset),
                                                color: Theme.of(context).colorScheme.primary,
                                                onPressed: () => _showResetPasswordModal(u),
                                              ),
                                            ),
                                          )),
                                          DataCell(Align(
                                            alignment: Alignment.center,
                                            child: CustomButton(
                                              text: 'Editar',
                                              icon: Icons.edit,
                                              onPressed: () => _showUserModal(u),
                                            ),
                                          )),
                                        ],
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: isMobile ? 12.0 : 16.0, vertical: 12.0),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              CustomButton(
                text: 'Crear Nuevo Usuario',
                icon: Icons.person_add,
                padding: isMobile ? const EdgeInsets.symmetric(horizontal: 14, vertical: 10) : null,
                onPressed: _showUserCheckModal,
              ),
              CustomButton(
                text: 'Crear Tercero',
                icon: Icons.business,
                backgroundColor: Colors.teal,
                padding: isMobile ? const EdgeInsets.symmetric(horizontal: 14, vertical: 10) : null,
                onPressed: _showBPartnerCheckModal,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobileUserCard(Map<String, dynamic> u) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bool isActive = u['IsActive'] == true;
    final bool isProtectedAdmin = u['Name'] == 'SuperUser' || u['AD_User_ID'] == 100;
    final String email = (u['EMail'] ?? '').toString().trim();
    final String company = (u['Company'] ?? '').toString().trim();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colorScheme.outlineVariant.withOpacity(0.7)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showUserModal(u),
        child: Padding(
          padding: const EdgeInsets.all(14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: (isActive ? Colors.green : Colors.grey).withOpacity(0.14),
                    child: Icon(
                      isProtectedAdmin ? Icons.shield : Icons.person,
                      size: 20,
                      color: isProtectedAdmin
                          ? Colors.grey.shade700
                          : (isActive ? Colors.green.shade700 : Colors.grey),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u['Name'] ?? 'Sin nombre',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        if (email.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            email,
                            style: TextStyle(fontSize: 12.5, color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                        if (company.isNotEmpty && company != 'Ninguna') ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(Icons.business, size: 13, color: colorScheme.outline),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  company,
                                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _buildRoleBadges(u),
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: colorScheme.outlineVariant.withOpacity(0.6)),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (isProtectedAdmin)
                    Tooltip(
                      message: 'El usuario administrador por defecto no puede ser inactivado',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.shield, color: Colors.grey, size: 18),
                          const SizedBox(width: 4),
                          Text(
                            'Protegido',
                            style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    )
                  else
                    CustomButton(
                      text: isActive ? 'Inactivar' : 'Activar',
                      backgroundColor: isActive ? Colors.red : Colors.green,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      onPressed: () => _toggleUserActive(u, !isActive),
                    ),
                  const Spacer(),
                  Tooltip(
                    message: 'Restablecer Contraseña',
                    child: IconButton(
                      icon: const Icon(Icons.lock_reset),
                      color: colorScheme.primary,
                      onPressed: () => _showResetPasswordModal(u),
                    ),
                  ),
                  const SizedBox(width: 4),
                  CustomButton(
                    text: 'Editar',
                    icon: Icons.edit,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    onPressed: () => _showUserModal(u),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildRoleBadges(Map<String, dynamic> u) {
    final bool isActive = u['IsActive'] == true;
    final bool hasValidRole = u['HasValidRole'] == true;
    final List<dynamic> rolesDetails = List.from(u['RolesDetails'] ?? []);
    rolesDetails.sort((a, b) {
      final roleA = (_roles[a['roleId']] ?? '').toUpperCase();
      final roleB = (_roles[b['roleId']] ?? '').toUpperCase();
      final aHasPrim = roleA.contains('PRIM');
      final bHasPrim = roleB.contains('PRIM');
      if (aHasPrim && !bHasPrim) return -1;
      if (!aHasPrim && bHasPrim) return 1;
      return roleA.compareTo(roleB);
    });

    List<Widget> badges = [];

    if (!hasValidRole && isActive) {
      badges.add(_buildBadge('Sin Acceso a Primhub', Colors.red.shade600, Icons.warning_amber_rounded));
    }
    if (rolesDetails.isEmpty && isActive) {
      badges.add(_buildBadge('Sin Roles Configurados', Colors.orange.shade700, Icons.info_outline));
    }

    for (var r in rolesDetails) {
      final rId = r['roleId'];
      final String roleName = _roles[rId] ?? 'Rol $rId';
      
      Color badgeColor = Colors.grey.shade600;
      if (_primhubRoles.containsKey(rId)) {
        if (roleName.toUpperCase().contains('ADMIN')) {
          badgeColor = Colors.blue.shade600;
        } else if (roleName.toUpperCase().contains('SUPPORT')) {
          badgeColor = Colors.orange.shade600;
        } else if (roleName.toUpperCase().contains('PROJECT')) {
          badgeColor = Colors.teal.shade600;
        }
      }
      
      // Si el usuario está inactivo, bajamos la intensidad de los colores
      if (!isActive) badgeColor = Colors.grey;

      badges.add(_buildBadge(roleName, badgeColor, Icons.security, isRole: true));
    }

    return badges;
  }

  Widget _buildBadge(String text, Color color, IconData icon, {bool isRole = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isRole ? Colors.transparent : color.withOpacity(0.1),
        border: Border.all(color: isRole ? color.withOpacity(0.5) : Colors.transparent),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserFilters(bool isMobile) {
    final searchField = CustomTextField(
      controller: _searchController,
      label: 'Buscar usuario o correo',
      prefixIcon: const Icon(Icons.search),
      onChanged: (val) => setState(() => _userSearchQuery = val),
      suffixIcon: _userSearchQuery.isNotEmpty
          ? IconButton(
              icon: const Icon(Icons.clear),
              onPressed: () {
                _searchController.clear();
                setState(() => _userSearchQuery = '');
              },
            )
          : null,
    );

    final roleFilterDropdown = SearchableDropdown<int?>(
      label: 'Filtrar por Rol',
      hintText: 'Todos los roles',
      value: _filterRoleId,
      displayText: _filterRoleId != null ? _roles[_filterRoleId] ?? '' : 'Todos los roles',
      onTap: () async {
        final items = [
          {'key': null, 'value': 'Todos los roles'},
          ..._roles.entries.map((e) => {'key': e.key, 'value': e.value})
        ];
        final res = await SearchableDropdown.openSearchModal<int?>(
          context: context,
          title: 'Rol',
          items: items,
          currentValue: _filterRoleId,
          getTitle: (item) => item['value'],
          getValue: (item) => item['key'],
        );
        if (mounted) setState(() => _filterRoleId = res);
      },
    );

    final bPartnerFilterDropdown = SearchableDropdown<int?>(
      label: 'Filtrar por Tercero',
      hintText: 'Todos los terceros',
      value: _filterBPartnerId,
      displayText: _filterBPartnerId != null
          ? _bPartners.firstWhere(
              (bp) => (bp['id'] ?? bp['C_BPartner_ID']) == _filterBPartnerId,
              orElse: () => <String, dynamic>{},
            )['Name'] ??
              'ID $_filterBPartnerId'
          : 'Todos los terceros',
      onTap: () async {
        final items = [
          {'id': null, 'Name': 'Todos los terceros'},
          ..._bPartners
        ];
        final res = await SearchableDropdown.openSearchModal<int?>(
          context: context,
          title: 'Tercero',
          items: items,
          currentValue: _filterBPartnerId,
          getTitle: (item) => item['Name'] ?? '',
          getValue: (item) => item['id'] ?? item['C_BPartner_ID'],
        );
        if (mounted) setState(() => _filterBPartnerId = res);
      },
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(isMobile ? 12 : 16, isMobile ? 12 : 16, isMobile ? 12 : 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isMobile) ...[
            searchField,
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: roleFilterDropdown),
                const SizedBox(width: 10),
                Expanded(child: bPartnerFilterDropdown),
              ],
            ),
          ] else
            Row(
              children: [
                Expanded(flex: 2, child: searchField),
                const SizedBox(width: 16),
                Expanded(child: roleFilterDropdown),
                const SizedBox(width: 16),
                Expanded(child: bPartnerFilterDropdown),
              ],
            ),
          SizedBox(height: isMobile ? 10 : 16),
          Wrap(
            alignment: isMobile ? WrapAlignment.start : WrapAlignment.center,
            spacing: isMobile ? 8 : 16,
            runSpacing: 8,
            children: [
              FilterChip(
                label: const Text('Usuarios Activos Primhub', style: TextStyle(fontWeight: FontWeight.bold)),
                selected: _filterActivePrimhubUsers,
                onSelected: (val) {
                  if (!val) {
                    ToastMessage.show(
                      context: context,
                      message: 'Aviso: Ahora se muestran todos los usuarios, incluyendo inactivos y sin acceso.',
                      type: ToastType.success,
                    );
                  }
                  setState(() {
                    _filterActivePrimhubUsers = val;
                    if (val) {
                      _filterNoValidRole = false;
                    }
                  });
                },
              ),
              FilterChip(
                label: const Text('Cliente'),
                selected: _filterClient,
                onSelected: (val) => setState(() => _filterClient = val),
              ),
              FilterChip(
                label: const Text('Rep. Comercial'),
                selected: _filterSalesRep,
                onSelected: (val) => setState(() => _filterSalesRep = val),
              ),
              FilterChip(
                label: const Text('Empleado'),
                selected: _filterEmployee,
                onSelected: (val) => setState(() => _filterEmployee = val),
              ),
              FilterChip(
                label: const Text('Proveedor'),
                selected: _filterVendor,
                onSelected: (val) => setState(() => _filterVendor = val),
              ),
              if (!_filterActivePrimhubUsers) ...[
                FilterChip(
                  label: const Text('Usuarios Sin Acceso'),
                  selected: _filterNoValidRole,
                  onSelected: (val) {
                    setState(() {
                      _filterNoValidRole = val;
                    });
                  },
                ),
              ]
            ],
          ),
        ],
      ),
    );
  }

  // --- TAB 2: Equipos Asignados ---

  Widget _buildTeamsTab(bool isMobile) {
    final colorScheme = Theme.of(context).colorScheme;
    final int totalTeamsCount = _teams.length;
    final int myTeamsCount = _teams.where(_isCurrentUserInTeam).length;

    final filteredTeams = _teams.where((t) {
      if (_filterOnlyMyTeams && !_isCurrentUserInTeam(t)) return false;
      if (_teamSearchQuery.isEmpty) return true;
      return t['Name'].toString().toLowerCase().contains(_teamSearchQuery.toLowerCase());
    }).toList();

    final searchField = CustomTextField(
      controller: _teamSearchController,
      label: 'Buscar equipo por Tercero',
      prefixIcon: const Icon(Icons.search),
      onChanged: (val) => setState(() => _teamSearchQuery = val),
      suffixIcon: _teamSearchQuery.isNotEmpty
          ? IconButton(
              icon: const Icon(Icons.clear),
              onPressed: () {
                _teamSearchController.clear();
                setState(() => _teamSearchQuery = '');
              },
            )
          : null,
    );

    final createTeamButton = CustomButton(
      text: 'Crear Equipo',
      icon: Icons.group_add,
      width: isMobile ? double.infinity : null,
      onPressed: () => _showTeamModal(null),
    );

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(isMobile ? 12 : 16, isMobile ? 12 : 16, isMobile ? 12 : 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isMobile) ...[
                searchField,
                const SizedBox(height: 10),
                createTeamButton,
              ] else
                Row(
                  children: [
                    Expanded(child: searchField),
                    const SizedBox(width: 16),
                    createTeamButton,
                  ],
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    showCheckmark: false,
                    avatar: Icon(
                      Icons.groups_outlined,
                      size: 18,
                      color: !_filterOnlyMyTeams ? colorScheme.onPrimaryContainer : colorScheme.onSurfaceVariant,
                    ),
                    label: Text(
                      'Todos los equipos ($totalTeamsCount)',
                      style: TextStyle(
                        fontWeight: !_filterOnlyMyTeams ? FontWeight.bold : FontWeight.w500,
                      ),
                    ),
                    selected: !_filterOnlyMyTeams,
                    onSelected: (_) => setState(() => _filterOnlyMyTeams = false),
                  ),
                  ChoiceChip(
                    showCheckmark: false,
                    avatar: Icon(
                      Icons.person_pin_circle_outlined,
                      size: 18,
                      color: _filterOnlyMyTeams ? colorScheme.onPrimaryContainer : colorScheme.primary,
                    ),
                    label: Text(
                      'Mis equipos ($myTeamsCount)',
                      style: TextStyle(
                        fontWeight: _filterOnlyMyTeams ? FontWeight.bold : FontWeight.w500,
                      ),
                    ),
                    selected: _filterOnlyMyTeams,
                    onSelected: (_) => setState(() => _filterOnlyMyTeams = true),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: filteredTeams.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _filterOnlyMyTeams ? Icons.group_off_outlined : Icons.search_off,
                          size: 48,
                          color: colorScheme.outline,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _filterOnlyMyTeams && _teamSearchQuery.isEmpty
                              ? 'Actualmente no perteneces a ningún equipo asignado.'
                              : 'No se encontraron equipos con los filtros aplicados.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 14),
                        ),
                        if (_filterOnlyMyTeams) ...[
                          const SizedBox(height: 14),
                          CustomButton(
                            text: 'Ver todos los equipos',
                            icon: Icons.groups,
                            onPressed: () => setState(() => _filterOnlyMyTeams = false),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: EdgeInsets.only(bottom: 16, top: isMobile ? 4 : 0),
                  children: filteredTeams.map((team) {
                    final users = team['Users'] as List<dynamic>;
                    final teamBpId = team['C_BPartner_ID'];
                    final bool isMyTeam = _isCurrentUserInTeam(team);

                    final bp = _bPartners.firstWhere(
                      (b) => (b['id'] ?? b['C_BPartner_ID']) == teamBpId,
                      orElse: () => {},
                    );
                    final sr = bp['SalesRep_ID'];
                    int? salesRepId;
                    String? salesRepName;
                    if (sr != null) {
                      if (sr is Map) {
                        salesRepId = sr['id'] is int ? sr['id'] : int.tryParse(sr['id'].toString());
                        if (sr['identifier'] != null) {
                          salesRepName = sr['identifier'].toString();
                        }
                      } else {
                        salesRepId = int.tryParse(sr.toString());
                      }
                    }
                    if (salesRepId != null && salesRepName == null) {
                      final srUser = _allUsers.cast<Map<String, dynamic>?>().firstWhere(
                        (u) => (u?['AD_User_ID'] ?? u?['id']) == salesRepId,
                        orElse: () => null,
                      );
                      salesRepName = srUser?['Name'] ?? 'ID $salesRepId';
                    }
                    final isSalesRepInTeam = salesRepId != null &&
                        users.any((u) => (u['AD_User_ID'] ?? u['id']) == salesRepId);

                    final key = _teamKeys.putIfAbsent(teamBpId, () => GlobalKey());
                    final tileController = _teamTileControllers.putIfAbsent(teamBpId, () => ExpansionTileController());

                    final Widget salesRepBadge = salesRepName != null
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: (isSalesRepInTeam ? Colors.green : Colors.amber).withOpacity(0.12),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: (isSalesRepInTeam ? Colors.green : Colors.amber.shade800).withOpacity(0.4),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.star,
                                  size: 13,
                                  color: isSalesRepInTeam ? Colors.green.shade700 : Colors.amber.shade900,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'Rep. Comercial: $salesRepName${isSalesRepInTeam ? '' : ' (No asignado al equipo)'}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isSalesRepInTeam ? Colors.green.shade800 : Colors.amber.shade900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.grey.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'Sin Rep. Comercial asignado',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade600,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          );

                    final Widget myTeamBadge = Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: colorScheme.primary.withOpacity(0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_circle_outline, size: 13, color: colorScheme.primary),
                          const SizedBox(width: 4),
                          Text(
                            'Perteneces a este equipo',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    );

                    final Widget metadataWrap = Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Text(
                          '${users.length} ${users.length == 1 ? 'usuario' : 'usuarios'} en el equipo',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (isMyTeam) myTeamBadge,
                        salesRepBadge,
                      ],
                    );

                    return Card(
                      key: key,
                      margin: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 16, vertical: 6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: isMyTeam
                              ? colorScheme.primary.withOpacity(0.45)
                              : colorScheme.outlineVariant.withOpacity(0.5),
                          width: isMyTeam ? 1.2 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ExpansionTile(
                        controller: tileController,
                        key: PageStorageKey('team_${team['C_BPartner_ID']}'),
                        tilePadding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 16, vertical: isMobile ? 6 : 4),
                        onExpansionChanged: (isExpanded) {
                          if (isExpanded) {
                            for (final entry in _teamTileControllers.entries) {
                              if (entry.key != teamBpId) {
                                try {
                                  if (entry.value.isExpanded) {
                                    entry.value.collapse();
                                  }
                                } catch (_) {}
                              }
                            }
                          }
                        },
                        leading: isMobile ? null : const Icon(Icons.business_center),
                        title: isMobile
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Icon(Icons.business_center, size: 20, color: colorScheme.primary),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          team['Name'],
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  metadataWrap,
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      CustomButton(
                                        text: 'Ver contactos',
                                        icon: Icons.people_outline,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        onPressed: () => _showBPartnerContactsModal(bp, teamBpId),
                                      ),
                                      CustomButton(
                                        text: 'Añadir/editar',
                                        icon: Icons.edit,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        onPressed: () => _showTeamModal(team),
                                      ),
                                    ],
                                  ),
                                ],
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          team['Name'],
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                        ),
                                        const SizedBox(height: 4),
                                        metadataWrap,
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  CustomButton(
                                    text: 'Ver contactos',
                                    icon: Icons.people_outline,
                                    onPressed: () => _showBPartnerContactsModal(bp, teamBpId),
                                  ),
                                  const SizedBox(width: 8),
                                  CustomButton(
                                    text: 'Añadir/editar',
                                    icon: Icons.edit,
                                    onPressed: () => _showTeamModal(team),
                                  ),
                                ],
                              ),
                        children: [
                          if (salesRepName != null && !isSalesRepInTeam)
                            Container(
                              margin: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 16, vertical: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: Colors.amber.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.amber.withOpacity(0.35)),
                              ),
                              child: isMobile
                                  ? Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Icon(Icons.star_outline_rounded, size: 20, color: Colors.amber.shade900),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'El representante comercial de este tercero es $salesRepName, pero no ha sido agregado a este equipo de trabajo.',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  color: Colors.amber.shade900,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: TextButton.icon(
                                            onPressed: () => _showTeamModal(team),
                                            icon: const Icon(Icons.person_add_alt_1, size: 16),
                                            label: const Text('Gestionar equipo', style: TextStyle(fontSize: 12)),
                                          ),
                                        ),
                                      ],
                                    )
                                  : Row(
                                      children: [
                                        Icon(Icons.star_outline_rounded, size: 20, color: Colors.amber.shade900),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'El representante comercial de este tercero es $salesRepName, pero no ha sido agregado a este equipo de trabajo.',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: Colors.amber.shade900,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        TextButton.icon(
                                          onPressed: () => _showTeamModal(team),
                                          icon: const Icon(Icons.person_add_alt_1, size: 16),
                                          label: const Text('Gestionar equipo', style: TextStyle(fontSize: 12)),
                                        ),
                                      ],
                                    ),
                            ),
                          ...users.map((u) => _buildTeamMemberTile(
                                u: u,
                                bp: bp,
                                team: team,
                                salesRepId: salesRepId,
                                isMobile: isMobile,
                              )),
                        ],
                      ),
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildTeamMemberTile({
    required Map<String, dynamic> u,
    required Map<String, dynamic> bp,
    required Map<String, dynamic> team,
    required int? salesRepId,
    required bool isMobile,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final isActive = u['IsActive'] == true;
    final int? memberId = ((u['AD_User_ID'] ?? u['id']) as num?)?.toInt();
    final isSalesRep = salesRepId != null && memberId == salesRepId;
    final isCurrentUser = User.userID != null && memberId == User.userID;

    Future<void> onMakeLeader() async {
      final bpName = bp['Name'] ?? 'ID ${team['C_BPartner_ID']}';
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => CustomModal(
          title: 'Cambiar Líder de Equipo',
          content: Text(
            'Está a punto de cambiar el Representante Comercial del tercero $bpName.\n\n¿Está seguro que el usuario ${u['Name']} pasará a ser el líder del equipo y el encargado de la gestión del mismo?',
          ),
          actions: [
            CustomButton(text: 'Cancelar', backgroundColor: Colors.grey, onPressed: () => Navigator.pop(ctx, false)),
            CustomButton(
              text: 'Sí, Cambiar Líder',
              backgroundColor: colorScheme.primary.withOpacity(0.8),
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      );
      if (confirm == true) {
        if (memberId != null) {
          final ok = await UserManagementLogic.updateTeamLeader(team['C_BPartner_ID'], memberId);
          if (ok) {
            if (mounted) ToastMessage.show(context: context, message: 'Líder de equipo actualizado', type: ToastType.success);
            _loadData();
          } else {
            if (mounted) ToastMessage.show(context: context, message: 'Error al actualizar líder de equipo', type: ToastType.failure);
          }
        } else {
          if (mounted) ToastMessage.show(context: context, message: 'Error interno: ID del usuario no encontrado', type: ToastType.failure);
        }
      }
    }

    Future<void> onRemoveMember() async {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => CustomModal(
          title: 'Quitar Usuario',
          content: Text('¿Desea quitar a ${u['Name']} del equipo?'),
          actions: [
            CustomButton(text: 'Cancelar', backgroundColor: Colors.grey, onPressed: () => Navigator.pop(ctx, false)),
            CustomButton(text: 'Quitar', backgroundColor: Colors.red, onPressed: () => Navigator.pop(ctx, true)),
          ],
        ),
      );
      if (confirm == true) {
        final teamId = u['DevTeamID'];
        if (teamId != null) {
          final ok = await UserManagementLogic.saveTeam(team['C_BPartner_ID'], [], [teamId]);
          if (ok) {
            if (mounted) ToastMessage.show(context: context, message: 'Usuario quitado del equipo', type: ToastType.success);
            _loadData();
          } else {
            if (mounted) ToastMessage.show(context: context, message: 'Error al quitar usuario', type: ToastType.failure);
          }
        } else {
          if (mounted) ToastMessage.show(context: context, message: 'Error interno: ID del equipo no encontrado', type: ToastType.failure);
        }
      }
    }

    if (isMobile) {
      return InkWell(
        onTap: () => _showUserInfoModal(u, isTeamLeader: isSalesRep),
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colorScheme.outlineVariant.withOpacity(0.5))),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.person, color: isActive ? Colors.green : Colors.red, size: 22),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              u['Name'] ?? '',
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                            ),
                            if (isCurrentUser)
                              _buildBadge('Tú', colorScheme.primary, Icons.person_pin, isRole: false),
                            if (isSalesRep)
                              _buildBadge('Líder de Equipo', colorScheme.primary, Icons.star, isRole: false),
                          ],
                        ),
                        if ((u['EMail'] ?? '').toString().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            u['EMail'] ?? '',
                            style: TextStyle(fontSize: 12.5, color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                        if (isActive && u['HasValidRole'] != true)
                          Padding(
                            padding: const EdgeInsets.only(top: 4.0),
                            child: _buildBadge('Sin Acceso a Primhub', Colors.red.shade600, Icons.warning_amber_rounded),
                          ),
                        if (isActive && (u['RolesDetails'] == null || (u['RolesDetails'] as List).isEmpty))
                          Padding(
                            padding: const EdgeInsets.only(top: 4.0),
                            child: _buildBadge('Sin Roles Configurados', Colors.orange.shade700, Icons.info_outline),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Tooltip(
                    message: 'Ver Información',
                    child: IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.visibility, size: 20),
                      color: colorScheme.primary,
                      onPressed: () => _showUserInfoModal(u, isTeamLeader: isSalesRep),
                    ),
                  ),
                  if (!isSalesRep) ...[
                    Tooltip(
                      message: 'Hacer Líder de Equipo',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.star_border, size: 20),
                        color: colorScheme.primary.withOpacity(0.8),
                        onPressed: onMakeLeader,
                      ),
                    ),
                    Tooltip(
                      message: 'Quitar del Equipo',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.remove_circle_outline, size: 20),
                        color: colorScheme.error.withOpacity(0.8),
                        onPressed: onRemoveMember,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      );
    }

    return ListTile(
      onTap: () => _showUserInfoModal(u, isTeamLeader: isSalesRep),
      leading: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Icon(Icons.person, color: isActive ? Colors.green : Colors.red),
        ],
      ),
      title: Row(
        children: [
          Flexible(child: Text(u['Name'] ?? '')),
          if (isCurrentUser) ...[
            const SizedBox(width: 8),
            _buildBadge('Tú', colorScheme.primary, Icons.person_pin, isRole: false),
          ],
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(u['EMail'] ?? ''),
          if (isActive && u['HasValidRole'] != true)
            Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: _buildBadge('Sin Acceso a Primhub', Colors.red.shade600, Icons.warning_amber_rounded),
            ),
          if (isActive && (u['RolesDetails'] == null || (u['RolesDetails'] as List).isEmpty))
            Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: _buildBadge('Sin Roles Configurados', Colors.orange.shade700, Icons.info_outline),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isSalesRep) ...[
            _buildBadge('Líder de Equipo', colorScheme.primary, Icons.star, isRole: false),
            const SizedBox(width: 8),
          ],
          Tooltip(
            message: 'Ver Información',
            child: IconButton(
              icon: const Icon(Icons.visibility),
              color: colorScheme.primary,
              onPressed: () => _showUserInfoModal(u, isTeamLeader: isSalesRep),
            ),
          ),
          if (!isSalesRep) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: 'Hacer Líder de Equipo',
              child: IconButton(
                icon: const Icon(Icons.star_border),
                color: colorScheme.primary.withOpacity(0.8),
                onPressed: onMakeLeader,
              ),
            ),
            Tooltip(
              message: 'Quitar del Equipo',
              child: IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                color: colorScheme.error.withOpacity(0.8),
                onPressed: onRemoveMember,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // --- TAB 3: Directorio de Terceros ---

  Widget _buildBPartnersTab(bool isMobile) {
    final filteredBPartners = _bPartners.where((bp) {
      if (_bPartnerSearchQuery.isEmpty) return true;
      return bp['Name'].toString().toLowerCase().contains(_bPartnerSearchQuery.toLowerCase());
    }).toList();

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.all(isMobile ? 12.0 : 16.0),
          child: CustomTextField(
            controller: _bPartnerSearchController,
            label: 'Buscar Tercero por nombre',
            prefixIcon: const Icon(Icons.search),
            onChanged: (val) => setState(() => _bPartnerSearchQuery = val),
            suffixIcon: _bPartnerSearchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _bPartnerSearchController.clear();
                      setState(() => _bPartnerSearchQuery = '');
                    },
                  )
                : null,
          ),
        ),
        Expanded(
          child: filteredBPartners.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Text(
                      'No se encontraron terceros que coincidan con la búsqueda.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
                )
              : Padding(
                  padding: EdgeInsets.symmetric(horizontal: isMobile ? 12.0 : 16.0, vertical: 4.0),
                  child: ListView.builder(
                    itemCount: filteredBPartners.length,
                    itemBuilder: (context, index) {
                      final bp = filteredBPartners[index];
                      final bpId = bp['id'] ?? bp['C_BPartner_ID'];

                      final team = _teams.cast<Map<String, dynamic>?>().firstWhere(
                        (t) => t?['C_BPartner_ID'] == bpId,
                        orElse: () => null,
                      );

                      final String bpName = bp['Name'] ?? 'Sin nombre';
                      final String bpValue = (bp['Value'] != null && bp['Value'].toString().trim().isNotEmpty)
                          ? bp['Value'].toString().trim()
                          : ((bp['TaxID'] != null && bp['TaxID'].toString().trim().isNotEmpty)
                              ? bp['TaxID'].toString().trim()
                              : 'Sin código');
                      final String teamStatusText = team != null
                          ? 'Tiene un equipo asignado (${(team['Users'] as List).length} miembros)'
                          : 'Sin equipo asignado';

                      void onViewTeam() {
                        setState(() {
                          if (_teamSearchQuery.isNotEmpty) {
                            _teamSearchController.clear();
                            _teamSearchQuery = '';
                          }
                          if (_filterOnlyMyTeams && team != null && !_isCurrentUserInTeam(team)) {
                            _filterOnlyMyTeams = false;
                          }
                          _tabController.animateTo(1);
                        });
                        Future.delayed(const Duration(milliseconds: 300), () {
                          for (final entry in _teamTileControllers.entries) {
                            if (entry.key != bpId) {
                              try {
                                if (entry.value.isExpanded) {
                                  entry.value.collapse();
                                }
                              } catch (_) {}
                            }
                          }

                          final key = _teamKeys[bpId];
                          final tileCtrl = _teamTileControllers[bpId];

                          if (tileCtrl != null) {
                            try {
                              if (!tileCtrl.isExpanded) {
                                tileCtrl.expand();
                              }
                            } catch (_) {}
                          }

                          if (key != null && key.currentContext != null) {
                            Scrollable.ensureVisible(
                              key.currentContext!,
                              duration: const Duration(milliseconds: 500),
                              curve: Curves.easeInOut,
                              alignment: 0.1,
                            );
                          }
                        });
                      }

                      void onCreateTeam() {
                        _showTeamModal({
                          'C_BPartner_ID': bpId,
                          'Name': 'Equipo de $bpName',
                          'Users': [],
                        });
                      }

                      if (isMobile) {
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: Theme.of(context).colorScheme.outlineVariant.withOpacity(0.6),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 2),
                                      child: Icon(Icons.business, color: Colors.blueGrey, size: 28),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            bpName,
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Código: $bpValue',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            teamStatusText,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: team != null
                                                  ? Theme.of(context).colorScheme.primary
                                                  : Theme.of(context).colorScheme.onSurfaceVariant,
                                              fontWeight: team != null ? FontWeight.w500 : FontWeight.normal,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    CustomButton(
                                      text: 'Ver contactos',
                                      icon: Icons.people_outline,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      onPressed: () => _showBPartnerContactsModal(bp, bpId),
                                    ),
                                    team != null
                                        ? CustomButton(
                                            text: 'Ver equipo',
                                            icon: Icons.group,
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                            onPressed: onViewTeam,
                                          )
                                        : CustomButton(
                                            text: 'Crear equipo',
                                            icon: Icons.add,
                                            backgroundColor: Colors.teal,
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                            onPressed: onCreateTeam,
                                          ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          leading: const Icon(Icons.business, color: Colors.blueGrey, size: 36),
                          title: Text(bpName, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('Código: $bpValue\n$teamStatusText'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CustomButton(
                                text: 'Ver contactos',
                                icon: Icons.people_outline,
                                onPressed: () => _showBPartnerContactsModal(bp, bpId),
                              ),
                              const SizedBox(width: 8),
                              team != null
                                  ? CustomButton(
                                      text: 'Ver equipo',
                                      icon: Icons.group,
                                      onPressed: onViewTeam,
                                    )
                                  : CustomButton(
                                      text: 'Crear equipo',
                                      icon: Icons.add,
                                      backgroundColor: Colors.teal,
                                      onPressed: onCreateTeam,
                                    ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  void _showUserInfoModal(Map<String, dynamic> user, {bool isTeamLeader = false}) {
    showDialog(
      context: context,
      builder: (context) => CustomModal(
        title: 'Información del Usuario',
        width: 450,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isTeamLeader) ...[
              Row(
                children: [
                  Icon(Icons.star, color: Theme.of(context).colorScheme.primary, size: 20),
                  const SizedBox(width: 6),
                  Text('Líder de Equipo', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold, fontSize: 16)),
                ],
              ),
              const SizedBox(height: 12),
            ],
            Text('Nombre: ${user['Name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            Text('Email: ${user['EMail'] ?? ''}'),
            const SizedBox(height: 8),
            Text('Empresa: ${user['Company'] ?? ''}'),
            const SizedBox(height: 8),
            Text('Estado: ${user['IsActive'] == true ? 'Activo' : 'Inactivo'}'),
            const SizedBox(height: 8),
            const Text('Roles:', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _buildRoleBadges(user),
            ),
          ],
        ),
        actions: [
          CustomButton(text: 'Cerrar', onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
  }

  void _showBPartnerCheckModal() {
    showDialog(
      context: context,
      builder: (context) {
        return BPartnerFlowModal(
          onSuccess: _loadData,
        );
      }
    );
  }

  void _showTeamModal(Map<String, dynamic>? team) {
    List<Map<String, dynamic>> availableBPartners = _bPartners;
    if (team == null) {
      final teamBpIds = _teams.map((t) => t['C_BPartner_ID']).toSet();
      availableBPartners = _bPartners.where((bp) {
        final bpId = bp['id'] ?? bp['C_BPartner_ID'];
        return !teamBpIds.contains(bpId);
      }).toList();
    }

    showDialog(
      context: context,
      builder: (context) {
        return TeamModal(
          team: team,
          allUsers: _allUsers,
          bPartners: availableBPartners,
          onSuccess: _loadData,
        );
      }
    );
  }

  void _showBPartnerContactsModal(Map<String, dynamic> bp, int? bpId) {
    if (bpId == null) return;
    final String bpName = bp['Name'] ?? 'Tercero';

    showDialog(
      context: context,
      builder: (ctx) {
        String filterQuery = '';
        return StatefulBuilder(
          builder: (context, setModalState) {
            // Filtrar los usuarios que pertenecen a este tercero
            final allContacts = _allUsers.where((u) => u['C_BPartner_ID'] == bpId).toList();
            allContacts.sort((a, b) => (a['Name']?.toString() ?? '').toLowerCase().compareTo((b['Name']?.toString() ?? '').toLowerCase()));

            final filteredContacts = allContacts.where((u) {
              if (filterQuery.isEmpty) return true;
              final q = filterQuery.toLowerCase();
              final name = (u['Name'] ?? '').toString().toLowerCase();
              final email = (u['EMail'] ?? '').toString().toLowerCase();
              return name.contains(q) || email.contains(q);
            }).toList();

            final bool isMobile = MediaQuery.sizeOf(context).width < 700;
            final double modalContentHeight = isMobile
                ? (MediaQuery.sizeOf(context).height * 0.62).clamp(300.0, 480.0)
                : 480.0;

            return CustomModal(
              title: 'Contactos de $bpName',
              width: 700,
              scrollable: false,
              content: SizedBox(
                height: modalContentHeight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isMobile) ...[
                      CustomTextField(
                        label: 'Buscar contacto por nombre o correo',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        onChanged: (val) => setModalState(() => filterQuery = val),
                      ),
                      const SizedBox(height: 10),
                      CustomButton(
                        text: 'Crear Contacto',
                        icon: Icons.person_add,
                        width: double.infinity,
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showUserModal(null, initialBPartnerId: bpId);
                        },
                      ),
                    ] else
                      Row(
                        children: [
                          Expanded(
                            child: CustomTextField(
                              label: 'Buscar contacto por nombre o correo',
                              prefixIcon: const Icon(Icons.search, size: 20),
                              onChanged: (val) => setModalState(() => filterQuery = val),
                            ),
                          ),
                          const SizedBox(width: 12),
                          CustomButton(
                            text: 'Crear Contacto',
                            icon: Icons.person_add,
                            onPressed: () {
                              Navigator.pop(ctx);
                              _showUserModal(null, initialBPartnerId: bpId);
                            },
                          ),
                        ],
                      ),
                    const SizedBox(height: 10),
                    if (isMobile)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${filteredContacts.length} de ${allContacts.length} ${allContacts.length == 1 ? 'contacto' : 'contactos'}',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Solo usuarios con rol válido en Primhub pueden ser etiquetados',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontStyle: FontStyle.italic,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${filteredContacts.length} de ${allContacts.length} ${allContacts.length == 1 ? 'contacto' : 'contactos'}',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Solo usuarios con rol válido en Primhub pueden ser etiquetados',
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.primary,
                                fontStyle: FontStyle.italic,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    const Divider(height: 1),
                    const SizedBox(height: 8),
                    Expanded(
                      child: allContacts.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.people_outline, size: 48, color: Colors.grey.shade400),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Este tercero no tiene contactos registrados.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                                  ),
                                  const SizedBox(height: 16),
                                  CustomButton(
                                    text: 'Crear primer contacto',
                                    icon: Icons.person_add,
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      _showUserModal(null, initialBPartnerId: bpId);
                                    },
                                  ),
                                ],
                              ),
                            )
                          : filteredContacts.isEmpty
                              ? Center(
                                  child: Text(
                                    'No se encontraron contactos para "$filterQuery"',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.grey.shade600),
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: filteredContacts.length,
                                  separatorBuilder: (context, index) => const Divider(height: 1),
                                  itemBuilder: (context, index) {
                                    final u = filteredContacts[index];
                                    final bool isActive = u['IsActive'] == true;
                                    final bool hasValidRole = u['HasValidRole'] == true;

                                    if (isMobile) {
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                CircleAvatar(
                                                  radius: 18,
                                                  backgroundColor: isActive
                                                      ? (hasValidRole ? Colors.green.withOpacity(0.12) : Colors.orange.withOpacity(0.12))
                                                      : Colors.grey.withOpacity(0.12),
                                                  child: Icon(
                                                    Icons.person,
                                                    size: 20,
                                                    color: isActive
                                                        ? (hasValidRole ? Colors.green.shade700 : Colors.orange.shade800)
                                                        : Colors.grey,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Wrap(
                                                        spacing: 6,
                                                        runSpacing: 4,
                                                        crossAxisAlignment: WrapCrossAlignment.center,
                                                        children: [
                                                          Text(
                                                            u['Name'] ?? 'Sin nombre',
                                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                                          ),
                                                          if (!isActive)
                                                            Container(
                                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                              decoration: BoxDecoration(
                                                                color: Colors.red.withOpacity(0.1),
                                                                borderRadius: BorderRadius.circular(4),
                                                              ),
                                                              child: Text(
                                                                'Inactivo',
                                                                style: TextStyle(fontSize: 10, color: Colors.red.shade700, fontWeight: FontWeight.bold),
                                                              ),
                                                            ),
                                                        ],
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        u['EMail'] ?? 'Sin correo electrónico',
                                                        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Wrap(
                                                        spacing: 6,
                                                        runSpacing: 4,
                                                        children: [
                                                          if (hasValidRole && isActive)
                                                            _buildBadge('Tiene Acceso a Primhub', Colors.green.shade700, Icons.check_circle_outline),
                                                          ..._buildRoleBadges(u),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.end,
                                              children: [
                                                Tooltip(
                                                  message: 'Ver Información',
                                                  child: IconButton(
                                                    visualDensity: VisualDensity.compact,
                                                    icon: const Icon(Icons.visibility, size: 20),
                                                    color: Theme.of(context).colorScheme.primary,
                                                    onPressed: () => _showUserInfoModal(u),
                                                  ),
                                                ),
                                                Tooltip(
                                                  message: 'Editar Usuario',
                                                  child: IconButton(
                                                    visualDensity: VisualDensity.compact,
                                                    icon: const Icon(Icons.edit, size: 20),
                                                    color: Theme.of(context).colorScheme.primary,
                                                    onPressed: () {
                                                      Navigator.pop(ctx);
                                                      _showUserModal(u);
                                                    },
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      );
                                    }

                                    return ListTile(
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      leading: CircleAvatar(
                                        backgroundColor: isActive
                                            ? (hasValidRole ? Colors.green.withOpacity(0.12) : Colors.orange.withOpacity(0.12))
                                            : Colors.grey.withOpacity(0.12),
                                        child: Icon(
                                          Icons.person,
                                          color: isActive
                                              ? (hasValidRole ? Colors.green.shade700 : Colors.orange.shade800)
                                              : Colors.grey,
                                        ),
                                      ),
                                      title: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              u['Name'] ?? 'Sin nombre',
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                            ),
                                          ),
                                          if (!isActive)
                                            Container(
                                              margin: const EdgeInsets.only(left: 6),
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.red.withOpacity(0.1),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                'Inactivo',
                                                style: TextStyle(fontSize: 10, color: Colors.red.shade700, fontWeight: FontWeight.bold),
                                              ),
                                            ),
                                        ],
                                      ),
                                      subtitle: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const SizedBox(height: 2),
                                          Text(
                                            u['EMail'] ?? 'Sin correo electrónico',
                                            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                          ),
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              if (hasValidRole && isActive)
                                                _buildBadge('Tiene Acceso a Primhub', Colors.green.shade700, Icons.check_circle_outline),
                                              ..._buildRoleBadges(u),
                                            ],
                                          ),
                                        ],
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Tooltip(
                                            message: 'Ver Información',
                                            child: IconButton(
                                              icon: const Icon(Icons.visibility),
                                              color: Theme.of(context).colorScheme.primary,
                                              onPressed: () => _showUserInfoModal(u),
                                            ),
                                          ),
                                          Tooltip(
                                            message: 'Editar Usuario',
                                            child: IconButton(
                                              icon: const Icon(Icons.edit),
                                              color: Theme.of(context).colorScheme.primary,
                                              onPressed: () {
                                                Navigator.pop(ctx);
                                                _showUserModal(u);
                                              },
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                    ),
                  ],
                ),
              ),
              actions: [
                CustomButton(
                  text: 'Cerrar',
                  backgroundColor: Colors.grey.shade600,
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
