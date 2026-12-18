import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/models.dart';
import '../domain/worklist.dart';
import '../state/workspace.dart';
import 'care_screen.dart';
import 'care_transfer_dialogs.dart';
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<Workspace>();
    final account = state.account!;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final selected = state.selected;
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
        : selected != null
        ? CareScreen(
            key: ValueKey('${selected.id}:$page'),
            care: selected,
            initialTab: page == 2 || page == 7
                ? 1
                : page == 3
                ? 2
                : page == 4
                ? 3
                : 0,
          )
        : _list(state, wide);
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (wide) _sidebar(state),
            Expanded(
              child: Column(
                children: [
                  Container(
                    constraints: const BoxConstraints(minHeight: 56),
                    padding: EdgeInsets.symmetric(
                      horizontal: wide ? 28 : 16,
                      vertical: 8,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(bottom: BorderSide(color: line)),
                    ),
                    child: Row(
                      children: [
                        if (!wide) ...[
                          PopupMenuButton<int>(
                            tooltip: 'Menü',
                            onSelected: _navigate,
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 0,
                                child: Text('Ana Sayfa'),
                              ),
                              const PopupMenuItem(
                                value: 2,
                                child: Text('Egzersizler'),
                              ),
                              if (!state.ftrOnly)
                                const PopupMenuItem(
                                  value: 7,
                                  child: Text('Öğünler'),
                                ),
                              const PopupMenuItem(
                                value: 3,
                                child: Text('Gelişim'),
                              ),
                              const PopupMenuItem(
                                value: 4,
                                child: Text('Mesajlar'),
                              ),
                              if (account.isExpert)
                                const PopupMenuItem(
                                  value: 5,
                                  child: Text('Katılım İstekleri'),
                                ),
                              const PopupMenuItem(
                                value: 1,
                                child: Text('Profil'),
                              ),
                            ],
                          ),
                          const Brand(size: 16),
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                          child: Text(
                            page == 1
                                ? 'Hesap / Profil'
                                : selected != null
                                ? '${account.isExpert ? 'Hastalar' : 'Takiplerim'} / ${account.isExpert ? selected.patient : selected.clinic}'
                                : state.clinics.isNotEmpty
                                ? state.clinics.first['name']
                                : 'Takiplerim',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Hasta devirleri',
                          onPressed: () => showTransferInbox(context),
                          icon: const Icon(Icons.swap_horiz, size: 20),
                        ),
                        if (state.isDemo) ...[
                          const SizedBox(width: 12),
                          const StatusTag('DEMO', color: accent),
                          IconButton(
                            tooltip: 'Örnek hesabı değiştir',
                            onPressed: state.busy ? null : state.signOut,
                            icon: const Icon(Icons.swap_horiz, size: 19),
                          ),
                        ],
                        if (!wide)
                          IconButton(
                            tooltip: 'Çıkış yap',
                            onPressed: state.signOut,
                            icon: const Icon(Icons.logout, size: 18),
                          ),
                      ],
                    ),
                  ),
                  if (state.error != null)
                    MaterialBanner(
                      content: Text(state.error!),
                      backgroundColor: const Color(0xfffff4e6),
                      actions: [
                        TextButton(
                          onPressed: () => state.refresh(),
                          child: const Text('Yenile'),
                        ),
                        TextButton(
                          onPressed: state.clearError,
                          child: const Text('Kapat'),
                        ),
                      ],
                    ),
                  if (state.busy) const LinearProgressIndicator(minHeight: 2),
                  Expanded(child: body),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: (account.isExpert ? [0, 2, 4, 1] : [0, 3, 4, 1])
                  .indexOf(page)
                  .clamp(0, 3),
              onDestinationSelected: (value) => _navigate(
                (account.isExpert ? [0, 2, 4, 1] : [0, 3, 4, 1])[value],
              ),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_outlined),
                  label: account.isExpert ? 'Panel' : 'Bugün',
                ),
                NavigationDestination(
                  icon: Icon(
                    account.isExpert
                        ? Icons.fitness_center
                        : Icons.insights_outlined,
                  ),
                  label: account.isExpert ? 'Programlar' : 'Gelişim',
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
    if (value == 7 && context.read<Workspace>().ftrOnly) return;
    setState(() {
      page = value;
      filter = WorklistFilter.all;
      _search.clear();
    });
    if ([0, 1, 5, 6].contains(value)) {
      context.read<Workspace>().selectCare(null);
    }
    final selected = context.read<Workspace>().selected;
    if ((value == 7 && selected?.specialty != 'nutrition') ||
        (value == 2 && selected?.specialty == 'nutrition')) {
      context.read<Workspace>().selectCare(null);
    }
  }

  Widget _sidebar(Workspace state) {
    final expert = state.account!.isExpert;
    return Container(
      width: 246,
      padding: const EdgeInsets.fromLTRB(18, 28, 18, 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 10, bottom: 32),
            child: Brand(size: 23),
          ),
          _nav(Icons.home_outlined, expert ? 'Uzman Paneli' : 'Ana Sayfa', 0),
          if (expert) _nav(Icons.people_outline, 'Hasta Takibi', 6),
          _nav(
            Icons.fitness_center,
            expert ? 'Egzersiz Atama' : 'Egzersizler',
            2,
          ),
          if (!state.ftrOnly)
            _nav(
              Icons.restaurant_outlined,
              expert ? 'Öğün Planları' : 'Öğünlerim',
              7,
            ),
          _nav(
            Icons.insights_outlined,
            expert ? 'Muayene ve Ölçümler' : 'Gelişim',
            3,
          ),
          _nav(
            Icons.chat_bubble_outline,
            'Mesajlar',
            4,
            unread: state.unreadMessages,
          ),
          if (expert) _nav(Icons.person_add_alt, 'Katılım İstekleri', 5),
          if (!expert)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: ListTile(
                leading: const Icon(Icons.add_business_outlined, size: 20),
                title: const Text(
                  'Kliniğe Katıl',
                  style: TextStyle(fontSize: 13),
                ),
                onTap: join,
              ),
            ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView(
              children: state.relationships
                  .where((care) => care.approved)
                  .map(
                    (care) => ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                      selected: state.selected?.id == care.id,
                      selectedTileColor: accentSurface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      leading: Icon(
                        care.specialty == 'nutrition'
                            ? Icons.restaurant_outlined
                            : Icons.person_outline,
                        size: 18,
                        color: muted,
                      ),
                      title: Text(
                        expert ? care.patient : care.clinic,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: care.unread > 0
                          ? StatusTag('${care.unread}', color: accent)
                          : null,
                      onTap: () {
                        if ([1, 5].contains(page)) setState(() => page = 0);
                        state.selectCare(care);
                      },
                    ),
                  )
                  .toList(),
            ),
          ),
          const Divider(),
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: Avatar(state.account!.name, size: 34),
            title: Text(
              state.account!.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              expert ? 'Uzman' : 'Hasta',
              style: const TextStyle(fontSize: 11, color: muted),
            ),
            onTap: () => _navigate(1),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(
              alignment: Alignment.centerLeft,
              foregroundColor: muted,
            ),
            onPressed: state.signOut,
            icon: const Icon(Icons.logout, size: 17),
            label: const Text('Çıkış yap'),
          ),
        ],
      ),
    );
  }

  Widget _nav(IconData icon, String title, int index, {int unread = 0}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Material(
          color: page == index ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: ListTile(
            minTileHeight: 46,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
            selected: page == index,
            selectedTileColor: Colors.transparent,
            selectedColor: Colors.white,
            textColor: muted,
            iconColor: muted,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14),
            minLeadingWidth: 20,
            leading: Icon(icon, size: 20),
            title: Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
            trailing: unread > 0 ? StatusTag('$unread', color: accent) : null,
            onTap: () => _navigate(index),
          ),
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
    final worklist = expert && (page == 0 || page == 2);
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
          if (page == 0 && expert) ...[
            WorkspaceSummary(
              relationships: state.relationships,
              expert: expert,
              onMessages: () => _navigate(4),
              onRequests: () => _navigate(5),
            ),
            const SizedBox(height: 26),
          ],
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
                return Panel(
                  padding: EdgeInsets.zero,
                  child: Column(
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
                  ),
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
      onTap: () => state.selectCare(care),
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

  Widget _pending(List<Care> pending, bool expert) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Katılım istekleri'),
        const SizedBox(height: 12),
        ...pending.map(
          (care) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Wrap(
              spacing: 14,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Avatar(expert ? care.patient : care.expert, size: 36),
                Text(
                  expert ? care.patient : care.clinic,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (expert) ...[
                  OutlinedButton(
                    onPressed: approving ? null : () => decide(care, false),
                    child: const Text('Reddet'),
                  ),
                  FilledButton(
                    onPressed: approving ? null : () => decide(care, true),
                    child: const Text('Onayla'),
                  ),
                ] else
                  const StatusTag('Onay bekliyor'),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
