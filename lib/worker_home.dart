import 'package:material_ui/material_ui.dart';

import 'main.dart';

class WorkerHomeScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  final ApiService api;

  const WorkerHomeScreen({
    super.key,
    required this.user,
    required this.api,
  });

  @override
  State<WorkerHomeScreen> createState() => _WorkerHomeScreenState();
}

class _WorkerHomeScreenState extends State<WorkerHomeScreen> {
  static const _navy = Color(0xFF0F2147);
  static const _navyDark = Color(0xFF0B1938);
  static const _navyCard = Color(0xFF162C5B);
  static const _orange = Color(0xFFFF9D00);
  static const _green = Color(0xFF10B981);
  static const _blue = Color(0xFF65A9FF);

  int _tabIndex = 0;
  bool _loading = true;
  bool _loggingOut = false;
  bool _disponible = true;

  Map<String, dynamic> _workerProfile = {};
  List<Map<String, dynamic>> _disponibles = [];
  List<Map<String, dynamic>> _misTrabajos = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _safeGet('/trabajadores/me'),
        _safeGet('/solicitudes/disponibles'),
        _safeGet('/solicitudes/trabajador'),
      ]);
      if (!mounted) return;

      final profileRaw = results[0];
      final dispList = _extractList(results[1]);
      final myJobsList = _extractList(results[2]);

      setState(() {
        if (profileRaw is Map) {
          _workerProfile = profileRaw.cast<String, dynamic>();
          final disp = _workerProfile['disponible'];
          if (disp is bool) _disponible = disp;
        }
        _disponibles = dispList;
        _misTrabajos = myJobsList;
      });
    } on SessionExpiredException {
      // Handled globally by ApiService.onSessionExpired.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<dynamic> _safeGet(String path) async {
    try {
      return await widget.api.getAuth(path);
    } on SessionExpiredException {
      rethrow;
    } catch (_) {
      return null;
    }
  }

  List<Map<String, dynamic>> _extractList(dynamic raw) {
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    }
    if (raw is Map) {
      final inner = raw['data'] ?? raw['items'] ?? raw['solicitudes'];
      if (inner is List) {
        return inner
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList();
      }
    }
    return [];
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      await widget.api.logout();
    } finally {
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            settings: const RouteSettings(name: '/auth'),
            builder: (_) => AuthScreen(api: widget.api),
          ),
          (_) => false,
        );
      }
    }
  }

  Future<void> _toggleDisponibilidad(bool value) async {
    setState(() => _disponible = value);
    final workerId = _workerProfile['id'];
    final path = workerId != null
        ? '/trabajadores/$workerId/disponibilidad'
        : '/trabajadores/me/disponibilidad';
    try {
      await widget.api.patchAuth(path, {'disponible': value});
      _snack(value
          ? 'Ahora estás disponible para recibir solicitudes'
          : 'Estado cambiado a no disponible');
    } on SessionExpiredException {
      // Handled globally.
    } on ApiException catch (e) {
      if (mounted) setState(() => _disponible = !value);
      _snack(e.message);
    } catch (_) {
      if (mounted) setState(() => _disponible = !value);
      _snack('No se pudo actualizar tu disponibilidad');
    }
  }

  Future<void> _acceptSolicitud(int id) async {
    try {
      await widget.api.patchAuth('/solicitudes/$id/aceptar', {});
      _snack('Solicitud #$id aceptada');
      await _loadData();
      if (mounted) setState(() => _tabIndex = 2);
    } on SessionExpiredException {
      // Handled globally.
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('No se pudo aceptar la solicitud');
    }
  }

  Future<void> _updateSolicitudEstado(int id, String estado) async {
    try {
      await widget.api.patchAuth('/solicitudes/$id/estado', {'estado': estado});
      _snack('Trabajo actualizado a $estado');
      await _loadData();
    } on SessionExpiredException {
      // Handled globally.
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('No se pudo actualizar el estado del trabajo');
    }
  }

  Future<void> _showReportIncidenteDialog(int solicitudId) async {
    final motivoCtrl = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _navyCard,
        title: Text(
          'Reportar incidente (#$solicitudId)',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: motivoCtrl,
          maxLines: 3,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'Describe lo ocurrido',
            labelStyle: const TextStyle(color: Colors.white70),
            hintText: 'Ej. El cliente no se encontraba en la dirección',
            hintStyle: const TextStyle(color: Colors.white38),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.white30),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _blue),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar', style: TextStyle(color: Colors.white70)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: _orange,
              foregroundColor: _navy,
            ),
            child: const Text('Enviar reporte'),
          ),
        ],
      ),
    );
    final desc = motivoCtrl.text.trim();
    motivoCtrl.dispose();
    if (submitted != true || desc.isEmpty) return;

    try {
      await widget.api.postAuth('/reporte-incidente', {
        'solicitudId': solicitudId,
        'descripcion': desc,
        'motivo': desc,
      });
      _snack('Incidente enviado al administrador');
    } on SessionExpiredException {
      // Handled globally.
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('No se pudo enviar el reporte');
    }
  }

  Future<void> _showEditProfileDialog() async {
    final ocupCtrl = TextEditingController(
      text: _workerProfile['ocupacion']?.toString() ?? '',
    );
    final bioCtrl = TextEditingController(
      text: _workerProfile['descripcion']?.toString() ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _navyCard,
        title: const Text(
          'Editar perfil profesional',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ocupCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Oficio / Especialidad',
                labelStyle: const TextStyle(color: Colors.white70),
                hintText: 'Ej. Plomería y gasodomésticos',
                hintStyle: const TextStyle(color: Colors.white38),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.white30),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _blue),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: bioCtrl,
              maxLines: 3,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Experiencia / Descripción',
                labelStyle: const TextStyle(color: Colors.white70),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.white30),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _blue),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar', style: TextStyle(color: Colors.white70)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: _orange,
              foregroundColor: _navy,
            ),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    final ocup = ocupCtrl.text.trim();
    final bio = bioCtrl.text.trim();
    ocupCtrl.dispose();
    bioCtrl.dispose();
    if (saved != true || ocup.isEmpty) return;

    final workerId = _workerProfile['id'];
    final path = workerId != null ? '/trabajadores/$workerId' : '/trabajadores/me';
    try {
      await widget.api.patchAuth(path, {
        'ocupacion': ocup,
        if (bio.isNotEmpty) 'descripcion': bio,
      });
      _snack('Perfil profesional actualizado');
      await _loadData();
    } on SessionExpiredException {
      // Handled globally.
    } on ApiException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('No se pudo actualizar el perfil');
    }
  }

  String get _estadoCuenta =>
      (_workerProfile['estado'] ?? widget.user['isActive'] ?? 'ACTIVO')
          .toString()
          .toUpperCase();

  bool get _isApproved => _estadoCuenta == 'ACTIVO';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _navy,
      body: IndexedStack(
        index: _tabIndex,
        children: [
          _buildInicioTab(),
          _buildDisponiblesTab(),
          _buildMisTrabajosTab(),
          _buildPerfilTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: _navyDark,
        indicatorColor: _orange.withValues(alpha: 0.24),
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined, color: Colors.white70),
            selectedIcon: Icon(Icons.dashboard, color: _orange),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: Icon(Icons.work_outline, color: Colors.white70),
            selectedIcon: Icon(Icons.work, color: _orange),
            label: 'Disponibles',
          ),
          NavigationDestination(
            icon: Icon(Icons.handyman_outlined, color: Colors.white70),
            selectedIcon: Icon(Icons.handyman, color: _orange),
            label: 'Trabajos',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline, color: Colors.white70),
            selectedIcon: Icon(Icons.person, color: _orange),
            label: 'Perfil',
          ),
        ],
      ),
    );
  }

  Widget _buildInicioTab() {
    final fullName = widget.user['fullName']?.toString() ??
        widget.user['nombre']?.toString() ??
        'Trabajador';
    final firstName = fullName.split(' ').first;
    final activos = _misTrabajos
        .where((s) => s['estado']?.toString().toLowerCase() == 'en proceso')
        .toList();
    final completados = _misTrabajos
        .where((s) => s['estado']?.toString().toLowerCase() == 'completada')
        .toList();
    final rating = _workerProfile['calificacionPromedio']?.toString() ?? '5.0';

    return RefreshIndicator(
      onRefresh: _loadData,
      color: _orange,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.of(context).padding.top + 16,
              20,
              20,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [_navyDark, _navyCard],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hola, $firstName',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 25,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _workerProfile['ocupacion']?.toString() ??
                                'Profesional Handy',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actualizar',
                      onPressed: _loading ? null : _loadData,
                      icon: const Icon(Icons.refresh, color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0x44243250),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _disponible ? Icons.check_circle : Icons.pause_circle,
                        color: _disponible ? const Color(0xFF34D399) : _orange,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _disponible
                              ? 'Disponible para solicitudes'
                              : 'No disponible temporalmente',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      Switch(
                        value: _disponible,
                        activeThumbColor: _orange,
                        onChanged: _isApproved ? _toggleDisponibilidad : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!_isApproved) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF1DD),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info, color: Color(0xFF3B82F6)),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Tu perfil está pendiente de aprobación del administrador. Cuando sea activado podrás aceptar trabajos.',
                            style: TextStyle(
                              color: Colors.black87,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.55,
                  children: [
                    _kpiCard(
                      title: 'Disponibles',
                      value: '${_disponibles.length}',
                      icon: Icons.work_outline,
                      accent: _orange,
                      onTap: () => setState(() => _tabIndex = 1),
                    ),
                    _kpiCard(
                      title: 'En curso',
                      value: '${activos.length}',
                      icon: Icons.handyman,
                      accent: _blue,
                      onTap: () => setState(() => _tabIndex = 2),
                    ),
                    _kpiCard(
                      title: 'Completados',
                      value: '${completados.length}',
                      icon: Icons.verified,
                      accent: const Color(0xFF34D399),
                      onTap: () => setState(() => _tabIndex = 2),
                    ),
                    _kpiCard(
                      title: 'Calificación',
                      value: rating,
                      icon: Icons.star,
                      accent: _orange,
                      onTap: () => setState(() => _tabIndex = 3),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Solicitudes recientes',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _tabIndex = 1),
                      child: const Text(
                        'Ver todas',
                        style: TextStyle(
                          color: _orange,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: CircularProgressIndicator(color: _orange),
                    ),
                  )
                else if (_disponibles.isEmpty)
                  _emptyBox('No hay solicitudes disponibles en tu zona.')
                else
                  ..._disponibles.take(3).map(_disponibleCard),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisponiblesTab() {
    return SafeArea(
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Solicitudes disponibles',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          Expanded(
            child: _disponibles.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _emptyBox('No hay solicitudes pendientes por aceptar.'),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _disponibles.length,
                    itemBuilder: (_, i) => _disponibleCard(_disponibles[i]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMisTrabajosTab() {
    return SafeArea(
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Mis trabajos',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          Expanded(
            child: _misTrabajos.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [_emptyBox('Aún no tienes trabajos asignados.')],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _misTrabajos.length,
                    itemBuilder: (_, i) => _myJobCard(_misTrabajos[i]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPerfilTab() {
    final name = widget.user['fullName']?.toString() ??
        widget.user['nombre']?.toString() ??
        'Trabajador';
    final email = widget.user['email']?.toString() ?? '';
    final ocupacion =
        _workerProfile['ocupacion']?.toString() ?? 'Servicios generales';

    return SafeArea(
      child: Center(
        child: Card(
          color: _navyCard,
          margin: const EdgeInsets.all(24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 38,
                  backgroundColor: _orange.withValues(alpha: 0.2),
                  child: const Icon(Icons.handyman, size: 36, color: _orange),
                ),
                const SizedBox(height: 14),
                Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(email, style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 6),
                Text(
                  ocupacion,
                  style: const TextStyle(
                    color: _blue,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Chip(
                  backgroundColor:
                      _isApproved ? const Color(0xFF34D399) : _orange,
                  label: Text(
                    'TRABAJADOR • $_estadoCuenta',
                    style: const TextStyle(
                      color: _navy,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _showEditProfileDialog,
                    style: FilledButton.styleFrom(
                      backgroundColor: _orange,
                      foregroundColor: _navy,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: const Icon(Icons.edit),
                    label: const Text(
                      'Editar perfil profesional',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _loggingOut ? null : _logout,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _orange,
                      side: const BorderSide(color: _orange),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: const Icon(Icons.logout),
                    label: Text(
                      _loggingOut ? 'Cerrando sesión...' : 'Cerrar sesión',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _disponibleCard(Map<String, dynamic> s) {
    final id = s['id'] as int;
    final desc = s['descripcion']?.toString() ?? 'Solicitud de servicio';
    final dir = s['direccion']?.toString() ?? '';
    final oficio = s['oficio']?.toString() ?? '';

    return Card(
      color: _navyCard,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Solicitud #$id',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15.5,
                    ),
                  ),
                ),
                if (oficio.isNotEmpty) _chip(oficio.toUpperCase(), _blue),
              ],
            ),
            const SizedBox(height: 6),
            Text(desc, style: const TextStyle(color: Colors.white70)),
            if (dir.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '📍 $dir',
                style: const TextStyle(color: Colors.white60, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isApproved ? () => _acceptSolicitud(id) : null,
                style: FilledButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Aceptar trabajo'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _myJobCard(Map<String, dynamic> s) {
    final id = s['id'] as int;
    final desc = s['descripcion']?.toString() ?? 'Trabajo';
    final dir = s['direccion']?.toString() ?? '';
    final estado = s['estado']?.toString() ?? 'En proceso';
    final isInProgress = estado.toLowerCase() == 'en proceso';

    final color = switch (estado.toLowerCase()) {
      'completada' => const Color(0xFF34D399),
      'cancelada' => Colors.redAccent,
      _ => _orange,
    };

    return Card(
      color: _navyCard,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Trabajo #$id',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15.5,
                    ),
                  ),
                ),
                _chip(estado.toUpperCase(), color),
              ],
            ),
            const SizedBox(height: 6),
            Text(desc, style: const TextStyle(color: Colors.white70)),
            if (dir.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '📍 $dir',
                style: const TextStyle(color: Colors.white60, fontSize: 12.5),
              ),
            ],
            if (isInProgress) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _updateSolicitudEstado(id, 'Completada'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _green,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.task_alt, size: 18),
                      label: const Text('Completar'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _showReportIncidenteDialog(id),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _orange,
                      side: const BorderSide(color: _orange),
                    ),
                    icon: const Icon(Icons.report_problem_outlined, size: 18),
                    label: const Text('Incidente'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kpiCard({
    required String title,
    required String value,
    required IconData icon,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _navyCard,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: accent, size: 22),
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _emptyBox(String text) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _navyCard,
        borderRadius: BorderRadius.circular(16),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white70),
      ),
    );
  }
}
