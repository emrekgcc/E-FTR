import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../domain/models.dart';
import '../state/workspace.dart';
import 'care_screen.dart';
import 'profile_screen.dart';
import 'theme.dart';
import 'person_avatar.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int page = 0;
  String query = '';
  bool approving = false;

  Future<void> join() async {
    final code = TextEditingController();
    final form = GlobalKey<FormState>();
    bool sending = false;
    final state = context.read<Workspace>();
    await showDialog(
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
                      if (!context.mounted) return;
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

  String filter = 'all';
  String? clinicFilter;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<Workspace>();
    final account = state.account!;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final selected = state.selected;
    final body = page == 1
        ? const ProfileScreen()
        : selected != null
        ? CareScreen(key: ValueKey(selected.id), care: selected)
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
              selectedIndex: page,
              onDestinationSelected: (value) => _navigate(value),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.people_outline),
                  label: account.isExpert ? 'Hastalar' : 'Takiplerim',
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
    setState(() => page = value);
    context.read<Workspace>().selectCare(null);
  }

  Widget _sidebar(Workspace state) {
    final account = state.account!;
    return Container(
      width: 210,
      color: sidebar,
      padding: const EdgeInsets.fromLTRB(14, 24, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 10, bottom: 34),
            child: Brand(light: true, size: 20),
          ),
          _nav(
            Icons.people_outline,
            account.isExpert ? 'Hastalar' : 'Takiplerim',
            0,
          ),
          _nav(Icons.tune_outlined, 'Profil', 1),
          if (page == 0 &&
              state.relationships.any((care) => care.approved)) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 30, 12, 10),
              child: Text(
                'KAYITLAR',
                style: TextStyle(
                  color: Color(0xff949bac),
                  fontSize: 10,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                children: state.relationships
                    .where((care) => care.approved)
                    .map((care) {
                      final selected = state.selected?.id == care.id;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Material(
                          color: selected
                              ? const Color(0xff323948)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                          child: ListTile(
                            dense: true,
                            minLeadingWidth: 18,
                            horizontalTitleGap: 10,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                            leading: Icon(
                              care.specialty == 'nutrition'
                                  ? Icons.restaurant_outlined
                                  : Icons.accessibility_new,
                              size: 16,
                              color: const Color(0xffa3abba),
                            ),
                            title: Text(
                              account.isExpert ? care.patient : care.clinic,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: selected
                                    ? Colors.white
                                    : const Color(0xffb9bfcd),
                              ),
                            ),
                            trailing: care.unread > 0
                                ? Text(
                                    '${care.unread}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.white,
                                    ),
                                  )
                                : null,
                            onTap: () => state.selectCare(care),
                          ),
                        ),
                      );
                    })
                    .toList(),
              ),
            ),
          ] else
            const Spacer(),
          const Divider(color: Color(0xff343a46)),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            minLeadingWidth: 28,
            horizontalTitleGap: 10,
            leading: Avatar(account.name, size: 30),
            title: Text(
              account.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
            subtitle: Text(
              account.isExpert ? 'Uzman' : 'Hasta',
              style: const TextStyle(fontSize: 11, color: Color(0xffa3abba)),
            ),
            onTap: () => _navigate(1),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xffb9bfcd),
              alignment: Alignment.centerLeft,
            ),
            onPressed: state.signOut,
            icon: const Icon(Icons.logout, size: 16),
            label: const Text('Çıkış yap'),
          ),
        ],
      ),
    );
  }

  Widget _nav(IconData icon, String title, int index) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: ListTile(
      dense: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      selected: page == index,
      selectedTileColor: const Color(0xff323948),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minLeadingWidth: 20,
      horizontalTitleGap: 10,
      leading: Icon(
        icon,
        size: 18,
        color: page == index ? Colors.white : const Color(0xffa3abba),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: page == index ? Colors.white : const Color(0xffa3abba),
        ),
      ),
      onTap: () => _navigate(index),
    ),
  );

  Widget _list(Workspace state, bool wide) {
    final expert = state.account!.isExpert;
    final approved = state.relationships
        .where((care) => care.approved)
        .toList();
    final pending = state.relationships
        .where((care) => care.status == 'pending')
        .toList();
    final active =
        approved
            .where(
              (care) =>
                  (clinicFilter == null || care.clinicId == clinicFilter) &&
                  (filter != 'unread' || care.unread > 0) &&
                  '${care.patient} ${care.expert} ${care.clinic} ${care.data['diagnosis'] ?? ''}'
                      .toLowerCase()
                      .contains(query.toLowerCase()),
            )
            .toList()
          ..sort(
            (a, b) => (b.data['last_assessment_at'] as String? ?? '').compareTo(
              a.data['last_assessment_at'] as String? ?? '',
            ),
          );
    return RefreshIndicator(
      onRefresh: () => state.refresh(),
      child: ListView(
        padding: EdgeInsets.all(wide ? 28 : 16),
        children: [
          SectionTitle(
            expert ? 'Hastalar' : 'Takiplerim',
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
                    label: const Text('Ekibe katıl'),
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
              ChoiceChip(
                label: Text('Tümü  ${approved.length}'),
                selected: filter == 'all',
                onSelected: (_) => setState(() => filter = 'all'),
              ),
              ChoiceChip(
                label: Text(
                  'Mesaj var  ${approved.where((care) => care.unread > 0).length}',
                ),
                selected: filter == 'unread',
                onSelected: (_) => setState(() => filter = 'unread'),
              ),
              if (pending.isNotEmpty)
                ChoiceChip(
                  label: Text('Katılım istekleri  ${pending.length}'),
                  selected: filter == 'pending',
                  onSelected: (_) => setState(() => filter = 'pending'),
                ),
            ],
          ),
          const SizedBox(height: 18),
          if (filter == 'pending')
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
                      decoration: const InputDecoration(
                        hintText: 'Ad, klinik veya tanı ara',
                        prefixIcon: Icon(Icons.search, size: 19),
                        isDense: true,
                      ),
                      onChanged: (value) => setState(() => query = value),
                    ),
                  ),
                  if (expert && state.clinics.length > 1)
                    SizedBox(
                      width: 220,
                      child: DropdownButtonFormField<String>(
                        initialValue: clinicFilter ?? '',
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
                ],
              ),
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, size) {
                final table = size.maxWidth >= 720;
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
                          query.isNotEmpty || filter == 'unread'
                              ? 'Kayıt bulunamadı'
                              : expert
                              ? 'Hasta kaydı yok'
                              : 'Takip ekibi yok',
                          query.isEmpty && filter == 'all'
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
                          : 'Fizyoterapi · ${care.data['active_program_count'] ?? 0} program',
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
              width: table ? 72 : 42,
              child: care.unread > 0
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
