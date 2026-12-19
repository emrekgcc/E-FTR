import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/models.dart';
import '../domain/worklist.dart';
import '../state/workspace.dart';
import 'care_screen.dart';
import 'care_transfer_dialogs.dart';
import 'clinic_dashboard.dart';
import 'clinic_team_screen.dart';
import 'clinic_workspace_views.dart';
import 'profile_screen.dart';
import 'theme.dart';
import 'person_avatar.dart';
import 'workspace_summary.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int page = 0;
  int? _activeCareTab;
  bool _phoneNoticeDismissed = false;
  final _search = TextEditingController();
  bool approving = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> join() async {
    final code = TextEditingController();
    final form = GlobalKey<FormState>();
    bool sending = false;
    final state = context.read<Workspace>();
    final route = DialogRoute<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Takip ekibine katıl'),
          content: SizedBox(
            width: 360,
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Uzmanınızın verdiği kodu girin. Sağlık kayıtları ancak uzman onayından sonra açılır.',
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: code,
                    autofocus: true,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Katılım kodu',
                    ),
                    validator: (value) => (value?.trim().length ?? 0) < 6
                        ? 'Kodu kontrol edin.'
                        : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.pop(context),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: sending
                  ? null
                  : () async {
                      if (!form.currentState!.validate()) return;
                      update(() => sending = true);
                      final ok = await state.write(
                        'POST',
                        '/v1/relationships/join',
                        {'code': code.text.trim()},
                      );
                      if (!context.mounted ||
                          ModalRoute.of(context)?.isCurrent != true) {
                        return;
                      }
                      if (ok) {
                        Navigator.pop(context);
                      } else {
                        update(() => sending = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              state.error ?? 'İşlem tamamlanamadı.',
                            ),
                          ),
                        );
                      }
                    },
              child: Text(sending ? 'Gönderiliyor…' : 'Katılım isteği gönder'),
            ),
          ],
        ),
      ),
    );
    await Navigator.of(context, rootNavigator: true).push(route);
    await route.completed;
    code.dispose();
  }

  Future<void> decide(Care care, bool accept) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(accept ? 'Katılımı onayla' : 'Katılımı reddet'),
        content: Text(
          accept
              ? '${care.patient} adlı hastanın doğru kişi olduğunu doğruladınız mı? Onayla birlikte hasta takip alanına erişir.'
              : '${care.patient} için katılım isteği reddedilecek.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(accept ? 'Onayla' : 'Reddet'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => approving = true);
    await context.read<Workspace>().write(
      'POST',
      '/v1/relationships/${care.id}/decision',
      {'decision': accept ? 'approved' : 'rejected'},
    );
    if (mounted) setState(() => approving = false);
  }

  WorklistFilter filter = WorklistFilter.all;
  WorklistSort sort = WorklistSort.recentAssessment;
  String? clinicFilter;

  String? _observedUser;
  Map<String, int> _observedUnread = {};
  Map<String, String> _observedStatuses = {};
  Map<String, int> _observedPrograms = {};
  int _observedRequests = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.watch<Workspace>();
    final user = state.account;
    if (user == null) return;
    final unread = {
      for (final care in state.relationships) care.id: care.unread,
    };
    final statuses = {
      for (final care in state.relationships) care.id: care.status,
    };
    final programs = {
      for (final care in state.relationships)
        care.id:
            (care.data['active_program_count'] as int?) ??
            (care.data['current_exercise_count'] as int?) ??
            0,
    };
    final pending = user.isExpert
        ? state.relationships.where((care) => care.status == 'pending').length
        : 0;
    if (_observedUser == user.id) {
      final incoming = state.relationships
          .where(
            (care) =>
                care.unread > (_observedUnread[care.id] ?? 0) &&
                !((_activeCareTab ?? _tabForPage(page)) == 3 &&
                    state.selected?.id == care.id),
          )
          .toList();
      final decision = user.isExpert
          ? null
          : state.relationships
                .where(
                  (care) =>
                      _observedStatuses[care.id] == 'pending' &&
                      (care.approved || care.status == 'rejected'),
                )
                .firstOrNull;
      final assigned = user.isExpert
          ? null
          : state.relationships
                .where(
                  (care) =>
                      care.approved &&
                      care.specialty == 'physiotherapy' &&
                      _observedStatuses[care.id] == 'approved' &&
                      programs[care.id]! > (_observedPrograms[care.id] ?? 0),
                )
                .firstOrNull;
      if (incoming.isNotEmpty ||
          pending > _observedRequests ||
          decision != null ||
          assigned != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || context.read<Workspace>().account?.id != user.id) {
            return;
          }
          final single = incoming.length == 1 ? incoming.single : null;
          final text = incoming.isNotEmpty
              ? (incoming.any(
                      (care) =>
                          care.data['last_message_kind'] == 'file' &&
                          care.data['last_message_from_self'] != true,
                    )
                    ? 'Yeni dosya paylaşıldı.'
                    : 'Yeni mesajınız var.')
              : decision != null
              ? (decision.approved
                    ? 'Katılım isteğiniz onaylandı.'
                    : 'Katılım isteğiniz reddedildi.')
              : assigned != null
              ? 'Yeni egzersiz programınız var.'
              : 'Yeni katılım isteği var.';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(text),
              action: SnackBarAction(
                label: 'Aç',
                onPressed: () {
                  if (single != null) {
                    final current = state.relationships
                        .where((care) => care.id == single.id && care.canOpen)
                        .firstOrNull;
                    if (current != null) _openCare(current, 4);
                  } else if (incoming.isNotEmpty) {
                    _navigate(4);
                  } else if (decision != null) {
                    _navigate(0);
                  } else if (assigned != null) {
                    final current = state.relationships
                        .where(
                          (care) => care.id == assigned.id && care.approved,
                        )
                        .firstOrNull;
                    if (current != null) _openCare(current, 2);
                  } else {
                    _navigate(5);
                  }
                },
              ),
            ),
          );
        });
      }
    }
    _observedUser = user.id;
    _observedUnread = unread;
    _observedStatuses = statuses;
    _observedPrograms = programs;
    _observedRequests = pending;
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<Workspace>();
    final account = state.account!;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final selected = state.selected;
    final nutritionOnly =
        !state.ftrOnly &&
        state.relationships.any(
          (care) => care.approved && care.specialty == 'nutrition',
        ) &&
        !state.relationships.any(
          (care) => care.approved && care.specialty == 'physiotherapy',
        );
    final mobileDestination = _mobileDestination(
      account.isExpert,
      selected != null,
    );
    final splitModule =
        account.isExpert &&
        [2, 3, 4, 7, 8].contains(page) &&
        MediaQuery.sizeOf(context).width >= 1180 &&
        MediaQuery.textScalerOf(context).scale(14) <= 19;
    final body = page == 5
        ? SingleChildScrollView(
            padding: EdgeInsets.all(wide ? 32 : 20),
            child: _pending(
              state.relationships
                  .where((care) => care.status == 'pending')
                  .toList(),
              account.isExpert,
            ),
          )
        : page == 1
        ? const ProfileScreen()
        : splitModule
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 332,
                child: ClinicModuleScreen(
                  key: ValueKey('module-split-$page'),
                  page: page,
                  expert: true,
                  relationships: state.relationships,
                  onOpen: (care) => _openCare(care, page),
                  onRefresh: state.refresh,
                  compact: true,
                  selectedId: selected?.id,
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: selected == null
                    ? _modulePrompt(page)
                    : CareScreen(
                        key: ValueKey('${selected.id}:split:$page'),
                        care: selected,
                        initialTab: _tabForPage(page),
                        embeddedSection: true,
                        onOpenRecord: () => _openCare(selected, 6),
                      ),
              ),
            ],
          )
        : selected != null
        ? CareScreen(
            key: ValueKey('${selected.id}:$page'),
            care: selected,
            initialTab: _tabForPage(page),
            onTabChanged: (tab) => setState(() => _activeCareTab = tab),
          )
        : page == 0 && account.isExpert
        ? ClinicDashboard(
            relationships: state.relationships,
            onSection: _navigate,
            onOpen: _openCare,
            onClinicManagement: () => _openClinicManagement(state),
            hasClinic: state.clinics.isNotEmpty,
          )
        : page == 0 && !account.isExpert
        ? PatientHomeScreen(
            relationships: state.relationships,
            onJoin: join,
            onRefresh: state.refresh,
            onOpen: _openCare,
          )
        : [2, 3, 4, 7, 8].contains(page)
        ? ClinicModuleScreen(
            key: ValueKey('module-$page'),
            page: page,
            expert: account.isExpert,
            relationships: state.relationships,
            onOpen: (care) => _openCare(care, page),
            onRefresh: state.refresh,
          )
        : _list(state, wide);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (wide)
              _desktopHeader(state)
            else if (!keyboardVisible)
              _mobileHeader(state),
            if (state.syncError != null) _connectionNotice(state),
            if (!wide &&
                !keyboardVisible &&
                page == 0 &&
                selected == null &&
                state.notificationAvailable &&
                !state.notificationActive &&
                !_phoneNoticeDismissed)
              _phoneNotice(state),
            if (state.error != null)
              MaterialBanner(
                content: Text(state.error!),
                backgroundColor: const Color(0xfffff4e6),
                actions: [
                  TextButton(
                    onPressed: () {
                      state.clearError();
                      state.refresh();
                    },
                    child: const Text('Yenile'),
                  ),
                  TextButton(
                    onPressed: state.clearError,
                    child: const Text('Kapat'),
                  ),
                ],
              ),
            if (state.busy) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _desktopNavigation(state),
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: ColoredBox(color: Colors.white, child: body),
                        ),
                      ],
                    )
                  : body,
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide || keyboardVisible
          ? null
          : NavigationBar(
              selectedIndex: mobileDestination,
              onDestinationSelected: (value) => _navigate(
                (account.isExpert
                    ? [0, 6, 4, 1]
                    : [0, nutritionOnly ? 7 : 2, 4, 1])[value],
              ),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_outlined),
                  label: account.isExpert ? 'Panel' : 'Bugün',
                ),
                NavigationDestination(
                  icon: Icon(
                    account.isExpert
                        ? Icons.people_outline
                        : nutritionOnly
                        ? Icons.restaurant_outlined
                        : Icons.fitness_center,
                  ),
                  label: account.isExpert
                      ? 'Hastalar'
                      : nutritionOnly
                      ? 'Öğünler'
                      : 'Egzersizler',
                ),
                NavigationDestination(
                  icon: Badge.count(
                    count: state.unreadMessages,
                    isLabelVisible: state.unreadMessages > 0,
                    child: const Icon(Icons.chat_bubble_outline),
                  ),
                  label: 'Mesajlar',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  label: 'Profil',
                ),
              ],
            ),
    );
  }

  void _navigate(int value) {
    final state = context.read<Workspace>();
    if (value == 7 && state.ftrOnly) return;
    setState(() {
      page = value;
      _activeCareTab = null;
      filter = WorklistFilter.all;
      _search.clear();
    });
    state.selectCare(null);
  }

  int _tabForPage(int value) => switch (value) {
    2 || 7 => 1,
    3 => 2,
    4 => 3,
    8 => 4,
    _ => 0,
  };

  int _mobileDestination(bool expert, bool hasSelection) {
    if (page == 1) return 3;
    if (hasSelection) {
      final tab = _activeCareTab ?? _tabForPage(page);
      if (tab == 3) return 2;
      return expert || tab == 1 ? 1 : 0;
    }
    if (page == 4) return 2;
    if (expert) return page == 0 || page == 5 ? 0 : 1;
    return page == 2 || page == 7 ? 1 : 0;
  }

  Widget _modulePrompt(int value) {
    final (title, description, icon) = switch (value) {
      2 => (
        'Egzersiz programı',
        'Program hazırlamak veya düzenlemek için hastayı seçin.',
        Icons.fitness_center,
      ),
      3 => (
        'Muayene ve ölçüm kaydı',
        'Muayene geçmişini ve gelişim ölçümlerini görmek için hastayı seçin.',
        Icons.monitor_heart_outlined,
      ),
      4 => (
        'Bir konuşma seçin',
        'Hastayı seçtiğinizde yazışmalar ve paylaşılan dosyalar burada açılır.',
        Icons.forum_outlined,
      ),
      7 => (
        'Öğün planı',
        'Öğün planını hazırlamak için hastayı seçin.',
        Icons.restaurant_outlined,
      ),
      _ => (
        'Hasta belgeleri',
        'Paylaşılan belgeleri görmek veya dosya eklemek için hastayı seçin.',
        Icons.folder_outlined,
      ),
    };
    return Center(child: EmptyState(title, description, icon: icon));
  }

  void _openCare(Care care, int section) {
    setState(() {
      page = section;
      _activeCareTab = _tabForPage(section);
    });
    context.read<Workspace>().selectCare(care);
  }

  Future<void> _openClinicManagement(Workspace state) async {
    if (state.clinics.isEmpty) {
      _navigate(1);
      return;
    }
    final clinic = state.clinics.length == 1
        ? state.clinics.single
        : await showDialog<Json>(
            context: context,
            builder: (dialog) => SimpleDialog(
              title: const Text('Klinik seçin'),
              children: [
                for (final clinic in state.clinics)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(dialog, clinic),
                    child: Text(clinic['name'] as String),
                  ),
              ],
            ),
          );
    if (!mounted || clinic == null) return;
    final current = state.clinics
        .where((item) => item['id'] == clinic['id'])
        .firstOrNull;
    if (current == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => ClinicTeamScreen(clinic: current)),
    );
  }

  Widget _connectionNotice(Workspace state) {
    final last = state.refreshedAt;
    final detail = last == null
        ? 'Kayıtlar henüz alınamadı.'
        : 'Son eşitleme ${last.hour.toString().padLeft(2, '0')}:${last.minute.toString().padLeft(2, '0')}.';
    return Container(
      color: const Color(0xfffff4e6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          const Icon(Icons.sync_problem, color: Color(0xff96601b), size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Tooltip(
              message: state.syncError!,
              child: Text(
                'Bağlantı yenilenemedi. $detail',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          TextButton(onPressed: state.refresh, child: const Text('Yenile')),
        ],
      ),
    );
  }

  Widget _phoneNotice(Workspace state) => ColoredBox(
    color: accentSurface,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      child: Row(
        children: [
          const Icon(Icons.notifications_none, color: accent, size: 21),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              state.notificationError ??
                  'Yeni mesaj ve dosyalar için telefon bildirimi al.',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          TextButton(
            onPressed: state.notificationBusy
                ? null
                : () => state.setPhoneNotifications(true),
            child: const Text('Aç'),
          ),
          IconButton(
            tooltip: 'Şimdi değil',
            onPressed: () => setState(() => _phoneNoticeDismissed = true),
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
    ),
  );

  int _pendingCount(Workspace state) => state.account!.isExpert
      ? state.relationships.where((care) => care.status == 'pending').length
      : 0;

  Future<void> _showNotifications() async {
    await showDialog<void>(
      context: context,
      builder: (dialog) => Consumer<Workspace>(
        builder: (context, current, _) {
          if (current.account == null) return const SizedBox.shrink();
          final unread = current.relationships
              .where((care) => care.unread > 0)
              .toList();
          final pending = _pendingCount(current);
          return AlertDialog(
            title: const Text('Bildirimler'),
            scrollable: true,
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (unread.isEmpty && pending == 0)
                    const EmptyState(
                      'Yeni bildirim yok',
                      'Yeni mesaj, dosya ve katılım istekleri burada görünür.',
                      icon: Icons.notifications_none,
                    ),
                  if (pending > 0)
                    ListTile(
                      leading: const Icon(Icons.person_add_alt_1_outlined),
                      title: Text('$pending bekleyen katılım isteği'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.pop(dialog);
                        _navigate(5);
                      },
                    ),
                  for (final care in unread)
                    ListTile(
                      leading: Icon(
                        care.data['last_message_kind'] == 'file'
                            ? Icons.attach_file
                            : Icons.forum_outlined,
                      ),
                      title: Text(
                        current.account!.isExpert ? care.patient : care.clinic,
                      ),
                      subtitle: Text(communicationLabel(care)),
                      trailing: StatusTag('${care.unread} yeni', color: accent),
                      onTap: () {
                        Navigator.pop(dialog);
                        _openCare(care, 4);
                      },
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Kapat'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _notificationButton(Workspace state, {bool light = false}) {
    final count = state.unreadMessages + _pendingCount(state);
    return IconButton(
      tooltip: count == 0 ? 'Bildirimler' : 'Bildirimler ($count yeni)',
      color: light ? Colors.white : ink,
      onPressed: _showNotifications,
      icon: Badge.count(
        count: count,
        isLabelVisible: count > 0,
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }

  Widget _desktopHeader(Workspace state) {
    final account = state.account!;
    final clinicName = state.clinics.length == 1
        ? state.clinics.first['name'] as String
        : state.clinics.isEmpty
        ? (account.isExpert
              ? 'Fizyoterapist çalışma alanı'
              : 'Hasta çalışma alanı')
        : '${state.clinics.length} klinik';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 7),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: line)),
      ),
      child: Row(
        children: [
          const Brand(size: 20),
          const SizedBox(width: 18),
          Container(width: 1, height: 26, color: line),
          const SizedBox(width: 18),
          Expanded(
            child: Text(
              clinicName,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: muted, fontWeight: FontWeight.w500),
            ),
          ),
          _notificationButton(state),
          IconButton(
            tooltip: 'Hasta devirleri',
            onPressed: () => showTransferInbox(context),
            icon: const Icon(Icons.swap_horiz, color: muted),
          ),
          if (state.isDemo)
            IconButton(
              tooltip: 'Örnek hesabı değiştir',
              onPressed: state.busy ? null : state.signOut,
              icon: const Icon(Icons.switch_account_outlined),
            ),
          const SizedBox(width: 8),
          Container(width: 1, height: 26, color: line),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: () => _navigate(1),
            icon: const Icon(Icons.account_circle_outlined, size: 20),
            label: const Text('Profil'),
          ),
          IconButton(
            tooltip: 'Çıkış yap',
            onPressed: state.signOut,
            icon: const Icon(Icons.logout, color: muted),
          ),
        ],
      ),
    );
  }

  Widget _desktopNavigation(Workspace state) {
    final expert = state.account!.isExpert;
    final items = <(int, String, IconData, int)>[
      (0, expert ? 'Uzman Paneli' : 'Ana Sayfa', Icons.view_agenda_outlined, 0),
      if (expert) (6, 'Hasta Takibi', Icons.people_outline, 0),
      (2, expert ? 'Egzersiz Atama' : 'Egzersizler', Icons.fitness_center, 0),
      if (!state.ftrOnly)
        (
          7,
          expert ? 'Öğün Planları' : 'Öğünlerim',
          Icons.restaurant_outlined,
          0,
        ),
      (
        3,
        expert ? 'Muayene ve Ölçümler' : 'Gelişim',
        Icons.monitor_heart_outlined,
        0,
      ),
      (4, 'Mesajlar', Icons.forum_outlined, state.unreadMessages),
      (8, 'Dosyalar', Icons.folder_outlined, 0),
      if (expert)
        (
          5,
          'Katılım İstekleri',
          Icons.person_add_alt_1_outlined,
          _pendingCount(state),
        ),
    ];
    final width = MediaQuery.textScalerOf(context).scale(14) > 20
        ? 138.0
        : 108.0;
    return SizedBox(
      width: width,
      child: ColoredBox(
        color: workspacePaper,
        child: FocusTraversalGroup(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            children: [
              for (final item in items) ...[
                if (item.$1 == 4 || item.$1 == 5)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Divider(height: 1),
                  ),
                _desktopNav(item.$1, item.$2, item.$3, item.$4),
              ],
              if (!expert)
                TextButton(
                  onPressed: join,
                  child: const Column(
                    children: [
                      Icon(Icons.add_business_outlined, size: 22),
                      SizedBox(height: 5),
                      Text('Kliniğe Katıl', textAlign: TextAlign.center),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _desktopNav(int index, String title, IconData icon, int count) {
    final selected = page == index;
    return Semantics(
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: TextButton(
          key: ValueKey('workspace-section-$index'),
          onPressed: () => _navigate(index),
          style: TextButton.styleFrom(
            foregroundColor: selected ? accent : muted,
            backgroundColor: selected ? accentSurface : Colors.transparent,
            minimumSize: const Size(0, 64),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(5),
            ),
            textStyle: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Badge.count(
                count: count,
                isLabelVisible: count > 0,
                child: Icon(icon, size: 22),
              ),
              const SizedBox(height: 6),
              Text(title, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mobileHeader(Workspace state) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: line)),
    ),
    child: Row(
      children: [
        PopupMenuButton<int>(
          tooltip: 'Menü',
          onSelected: _navigate,
          itemBuilder: (_) => [
            const PopupMenuItem(value: 0, child: Text('Ana Sayfa')),
            if (state.account!.isExpert)
              const PopupMenuItem(value: 6, child: Text('Hasta Takibi')),
            const PopupMenuItem(value: 2, child: Text('Egzersizler')),
            if (!state.ftrOnly)
              const PopupMenuItem(value: 7, child: Text('Öğünler')),
            const PopupMenuItem(value: 3, child: Text('Gelişim')),
            const PopupMenuItem(value: 4, child: Text('Mesajlar')),
            const PopupMenuItem(value: 8, child: Text('Dosyalar')),
            if (state.account!.isExpert)
              const PopupMenuItem(value: 5, child: Text('Katılım İstekleri')),
            const PopupMenuItem(value: 1, child: Text('Profil')),
          ],
        ),
        Expanded(
          child: Text(
            state.selected != null
                ? (state.account!.isExpert
                      ? state.selected!.patient
                      : state.selected!.clinic)
                : 'E-FTR',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        _notificationButton(state),
        IconButton(
          tooltip: 'Hasta devirleri',
          onPressed: () => showTransferInbox(context),
          icon: const Icon(Icons.swap_horiz),
        ),
        if (state.isDemo)
          IconButton(
            tooltip: 'Örnek hesabı değiştir',
            onPressed: state.busy ? null : state.signOut,
            icon: const Icon(Icons.switch_account_outlined),
          ),
        IconButton(
          tooltip: 'Çıkış yap',
          onPressed: state.signOut,
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
  );

  Widget _list(Workspace state, bool wide) {
    final expert = state.account!.isExpert;
    final selectedClinic = state.clinics.any((c) => c['id'] == clinicFilter)
        ? clinicFilter
        : null;
    final scoped = state.relationships.where(
      (care) =>
          (selectedClinic == null || care.clinicId == selectedClinic) &&
          (page != 7 || care.specialty == 'nutrition') &&
          (page != 2 || care.specialty != 'nutrition'),
    );
    final approved = scoped.where((care) => care.approved).toList();
    final pending = scoped.where((care) => care.status == 'pending').toList();
    final closed = scoped.where((care) => care.closed).toList();
    final worklist = expert;
    final query = _search.text.trim();
    final active = findWorklistPatients(
      filter == WorklistFilter.closed ? closed : approved,
      query: query,
      filter: filter,
      sort: expert ? sort : WorklistSort.recentAssessment,
    );

    ChoiceChip chip(String title, WorklistFilter value, int count) =>
        ChoiceChip(
          label: Text('$title  $count'),
          selected: filter == value,
          onSelected: (_) => setState(() => filter = value),
        );
    int count(WorklistFilter value) =>
        approved.where((care) => matchesWorklistFilter(care, value)).length;
    return RefreshIndicator(
      onRefresh: () => state.refresh(),
      child: ListView(
        padding: EdgeInsets.all(wide ? 28 : 16),
        children: [
          SectionTitle(
            page == 4
                ? 'Mesajlar · Takip Seç'
                : page == 3
                ? 'Gelişim · Takip Seç'
                : page == 2
                ? 'Egzersizler · Takip Seç'
                : page == 7
                ? 'Öğünler · Takip Seç'
                : expert
                ? 'Hasta Takibi'
                : 'Bugün',
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Kayıtları yenile',
                  onPressed: () => state.refresh(),
                  icon: const Icon(Icons.refresh, size: 20),
                ),
                if (!expert) ...[
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: join,
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Kod ile katıl'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              chip('Tümü', WorklistFilter.all, approved.length),
              chip(
                'Mesaj var',
                WorklistFilter.unread,
                count(WorklistFilter.unread),
              ),
              if (worklist) ...[
                chip(
                  'Muayene yok',
                  WorklistFilter.withoutAssessment,
                  count(WorklistFilter.withoutAssessment),
                ),
                chip(
                  'Güncel egzersiz programı yok',
                  WorklistFilter.withoutExercise,
                  count(WorklistFilter.withoutExercise),
                ),
              ],
              if (pending.isNotEmpty || filter == WorklistFilter.pending)
                chip(
                  'Katılım istekleri',
                  WorklistFilter.pending,
                  pending.length,
                ),
              if (closed.isNotEmpty || filter == WorklistFilter.closed)
                chip('Kapalı takipler', WorklistFilter.closed, closed.length),
            ],
          ),
          const SizedBox(height: 18),
          if (filter == WorklistFilter.pending)
            _pending(pending, expert)
          else ...[
            LayoutBuilder(
              builder: (context, size) => Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: size.maxWidth > 650 ? 350 : size.maxWidth,
                    child: TextField(
                      controller: _search,
                      decoration: InputDecoration(
                        hintText: 'Ad, klinik veya tanı ara',
                        prefixIcon: const Icon(Icons.search, size: 19),
                        isDense: true,
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Aramayı temizle',
                                icon: const Icon(Icons.clear),
                                onPressed: () => setState(_search.clear),
                              ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  if (expert && state.clinics.length > 1)
                    SizedBox(
                      width: 220,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(selectedClinic),
                        initialValue: selectedClinic ?? '',
                        isExpanded: true,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Klinik',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Tüm klinikler'),
                          ),
                          ...state.clinics.map(
                            (clinic) => DropdownMenuItem<String>(
                              value: clinic['id'],
                              child: Text(
                                clinic['name'],
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (value) => setState(
                          () => clinicFilter = value == '' ? null : value,
                        ),
                      ),
                    ),
                  if (expert)
                    SizedBox(
                      width: 220,
                      child: DropdownButtonFormField<WorklistSort>(
                        initialValue: sort,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Sıralama',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: WorklistSort.recentAssessment,
                            child: Text('Son muayene'),
                          ),
                          DropdownMenuItem(
                            value: WorklistSort.name,
                            child: Text('Hasta adı'),
                          ),
                          DropdownMenuItem(
                            value: WorklistSort.newRequest,
                            child: Text('Son katılım isteği'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) setState(() => sort = value);
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, size) {
                final table = size.maxWidth >= 720;
                if (!expert &&
                    active.isNotEmpty &&
                    filter != WorklistFilter.closed) {
                  return Wrap(
                    spacing: 18,
                    runSpacing: 18,
                    children: [
                      for (final care in active)
                        SizedBox(
                          width: size.maxWidth >= 700
                              ? (size.maxWidth - 18) / 2
                              : size.maxWidth,
                          child: PatientClinicCard(
                            care: care,
                            onOpen: () {
                              setState(() => page = 0);
                              state.selectCare(care);
                            },
                            onProgram: () {
                              setState(
                                () => page = care.specialty == 'nutrition'
                                    ? 7
                                    : 2,
                              );
                              state.selectCare(care);
                            },
                            onMessages: () {
                              setState(() => page = 4);
                              state.selectCare(care);
                            },
                          ),
                        ),
                    ],
                  );
                }
                return Column(
                  children: [
                    if (table)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        decoration: const BoxDecoration(
                          color: canvas,
                          border: Border(bottom: BorderSide(color: line)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: Text(
                                expert ? 'HASTA' : 'KLİNİK',
                                style: _columnStyle,
                              ),
                            ),
                            const Expanded(
                              flex: 4,
                              child: Text('TAKİP', style: _columnStyle),
                            ),
                            const Expanded(
                              flex: 2,
                              child: Text('SON MUAYENE', style: _columnStyle),
                            ),
                            const SizedBox(
                              width: 72,
                              child: Text('MESAJ', style: _columnStyle),
                            ),
                          ],
                        ),
                      ),
                    if (active.isEmpty)
                      EmptyState(
                        query.isNotEmpty || filter != WorklistFilter.all
                            ? 'Kayıt bulunamadı'
                            : expert
                            ? 'Hasta kaydı yok'
                            : 'Takip ekibi yok',
                        query.isEmpty && filter == WorklistFilter.all
                            ? 'Katılım isteği uzman tarafından onaylandıktan sonra takip açılır.'
                            : '',
                      ),
                    for (final care in active)
                      _careRow(state, care, expert, table),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Text(
              '${active.length} kayıt',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  static const _columnStyle = TextStyle(
    color: muted,
    fontSize: 10,
    fontWeight: FontWeight.w500,
    letterSpacing: .6,
  );

  Widget _careRow(
    Workspace state,
    Care care,
    bool expert,
    bool table,
  ) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: () => _openCare(care, page),
      key: ValueKey('patient-row-${care.id}'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: line)),
        ),
        child: Row(
          children: [
            Expanded(
              flex: table ? 4 : 1,
              child: Row(
                children: [
                  PersonAvatar(
                    name: expert ? care.patient : care.expert,
                    userId: care.data[expert ? 'patient_id' : 'expert_id'],
                    photoVersion:
                        care.data[expert
                            ? 'patient_photo_version'
                            : 'expert_photo_version'],
                    symbol: expert ? care.avatar : null,
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          expert ? care.patient : care.clinic,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          expert ? care.clinic : care.expert,
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                        if (!table &&
                            (care.data['diagnosis'] as String? ?? '')
                                .isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              care.data['diagnosis'],
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (table) ...[
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (care.data['diagnosis'] as String? ?? '').isEmpty
                          ? 'Tanı girilmedi'
                          : care.data['diagnosis'],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      care.specialty == 'nutrition'
                          ? 'Beslenme · ${care.data['nutrition_plan_count'] ?? 0} öğün planı'
                          : 'Fizyoterapi · ${care.data['current_exercise_count'] ?? care.data['active_program_count'] ?? 0} güncel program',
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Text(
                  care.data['last_assessment_at'] == null
                      ? '—'
                      : dayLabel(care.data['last_assessment_at']),
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ),
            ],
            SizedBox(
              width: table || care.closed ? 72 : 42,
              child: care.closed
                  ? const Align(
                      alignment: Alignment.centerLeft,
                      child: StatusTag('Kapalı', color: muted),
                    )
                  : care.unread > 0
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: StatusTag('${care.unread} yeni', color: accent),
                    )
                  : Icon(
                      Icons.chevron_right,
                      color: table ? line : muted,
                      size: 18,
                    ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _pending(List<Care> pending, bool expert) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(
        'Katılım istekleri',
        subtitle: '${pending.length} bekleyen istek',
      ),
      const SizedBox(height: 22),
      const Divider(height: 1),
      if (pending.isEmpty)
        const EmptyState(
          'Bekleyen katılım isteği yok',
          'Yeni istekler burada görünür.',
          icon: Icons.person_add_alt_1_outlined,
        ),
      for (final care in pending) ...[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final identity = Row(
                children: [
                  Avatar(expert ? care.patient : care.expert, size: 42),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          expert ? care.patient : care.clinic,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          expert ? care.clinic : care.expert,
                          style: const TextStyle(color: muted),
                        ),
                        if (care.data['requested_at'] != null)
                          Text(
                            dayLabel(care.data['requested_at']),
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                ],
              );
              final actions = expert
                  ? Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: approving
                              ? null
                              : () => decide(care, false),
                          child: const Text('Reddet'),
                        ),
                        FilledButton(
                          onPressed: approving
                              ? null
                              : () => decide(care, true),
                          child: const Text('Onayla'),
                        ),
                      ],
                    )
                  : const StatusTag('Onay bekliyor');
              return constraints.maxWidth >= 600 &&
                      MediaQuery.textScalerOf(context).scale(14) <= 20
                  ? Row(
                      children: [
                        Expanded(child: identity),
                        const SizedBox(width: 16),
                        actions,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [identity, const SizedBox(height: 12), actions],
                    );
            },
          ),
        ),
        const Divider(height: 1),
      ],
    ],
  );
}
