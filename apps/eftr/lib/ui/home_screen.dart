import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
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
      appBar: wide
          ? null
          : AppBar(
              title: const Text(
                'E–FTR',
                style: TextStyle(fontWeight: FontWeight.w800, color: teal),
              ),
              actions: [
                IconButton(
                  tooltip: 'Yenile',
                  onPressed: () => state.refresh(),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              Container(
                width: 228,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(right: BorderSide(color: line)),
                ),
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 8, bottom: 46),
                      child: Text(
                        'E–FTR',
                        style: TextStyle(
                          color: teal,
                          fontSize: 27,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                        ),
                      ),
                    ),
                    Text(
                      account.isExpert
                          ? 'KLİNİK ÇALIŞMA ALANI'
                          : 'KİŞİSEL TAKİP ALANI',
                      style: const TextStyle(
                        color: muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _nav(
                      Icons.people_outline,
                      account.isExpert ? 'Hastalarım' : 'Takip ekiplerim',
                      0,
                    ),
                    _nav(Icons.person_outline, 'Profilim', 1),
                    const Spacer(),
                    const Divider(),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: PersonAvatar(
                        name: account.name,
                        userId: account.id,
                        photoVersion: account.photoVersion,
                        symbol: account.avatar,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      account.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      account.isExpert ? 'Uzman hesabı' : 'Hasta hesabı',
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    TextButton.icon(
                      onPressed: () => state.signOut(),
                      icon: const Icon(Icons.logout, size: 17),
                      label: const Text('Çıkış yap'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: Column(
                children: [
                  if (state.error != null)
                    MaterialBanner(
                      content: Text(state.error!),
                      backgroundColor: const Color(0xfffff1df),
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
              onDestinationSelected: (index) {
                setState(() => page = index);
                if (index == 0) state.selectCare(null);
              },
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.people_outline),
                  label: account.isExpert ? 'Hastalarım' : 'Takip ekiplerim',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  label: 'Profilim',
                ),
              ],
            ),
    );
  }

  Widget _nav(IconData icon, String title, int index) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      selected: page == index,
      selectedTileColor: const Color(0xffeaf3ed),
      leading: Icon(icon, size: 21, color: page == index ? teal : muted),
      title: Text(title, style: TextStyle(color: page == index ? teal : muted)),
      onTap: () {
        setState(() => page = index);
        context.read<Workspace>().selectCare(null);
      },
    ),
  );

  Widget _list(Workspace state, bool wide) {
    final expert = state.account!.isExpert;
    final pending = state.relationships
        .where((care) => care.status == 'pending')
        .toList();
    final active = state.relationships
        .where(
          (care) =>
              care.approved &&
              '${care.patient} ${care.expert} ${care.clinic}'
                  .toLowerCase()
                  .contains(query.toLowerCase()),
        )
        .toList();
    return RefreshIndicator(
      onRefresh: () => state.refresh(),
      child: ListView(
        padding: EdgeInsets.all(wide ? 40 : 20),
        children: [
          Text(
            DateFormat('d MMMM yyyy, EEEE', 'tr').format(DateTime.now()),
            style: const TextStyle(color: muted, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Text(
            expert ? 'Takip, kaldığı yerden.' : 'Her adımda, birlikte.',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 10),
          Text(
            expert
                ? 'Hastalarınız, programları ve son geri bildirimleri.'
                : 'Uzmanlarınızla program ve gelişiminizi takip edin.',
            style: const TextStyle(color: muted),
          ),
          const SizedBox(height: 30),
          if (pending.isNotEmpty) ...[
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionTitle(
                    expert ? 'Katılım istekleri' : 'Onay bekleyen katılımlar',
                    subtitle: expert
                        ? 'Kimliği doğrulayın, ardından takibe başlayın.'
                        : 'Uzmanınız isteğinizi değerlendirdiğinde takip açılır.',
                  ),
                  const SizedBox(height: 16),
                  ...pending.map(
                    (care) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Wrap(
                        spacing: 16,
                        runSpacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Avatar(expert ? care.patient : care.expert, size: 38),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                expert ? care.patient : care.clinic,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                expert ? care.clinic : care.expert,
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          if (expert) ...[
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
                          ] else
                            const Chip(label: Text('Onay bekliyor')),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
          SectionTitle(
            expert ? 'Hastalarım' : 'Takip ekiplerim',
            subtitle: '${active.length} aktif takip',
            action: expert
                ? IconButton(
                    tooltip: 'Kayıtları yenile',
                    onPressed: () => state.refresh(),
                    icon: const Icon(Icons.refresh),
                  )
                : FilledButton.icon(
                    onPressed: join,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Ekibe katıl'),
                  ),
          ),
          const SizedBox(height: 18),
          TextField(
            decoration: const InputDecoration(
              hintText: 'İsim veya klinik ara',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) => setState(() => query = value),
          ),
          const SizedBox(height: 20),
          if (active.isEmpty)
            EmptyState(
              expert
                  ? 'Henüz hasta kaydı yok.'
                  : 'Takip ekibiniz burada görünecek.',
              expert
                  ? 'Hastanız klinik koduyla katılım isteği gönderdikten sonra onaylayabilirsiniz.'
                  : 'Uzmanınızın kodunu girerek katılım isteği gönderin.',
            ),
          ...active.map(
            (care) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: line),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => state.selectCare(care),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        PersonAvatar(
                          name: expert ? care.patient : care.expert,
                          userId:
                              care.data[expert ? 'patient_id' : 'expert_id'],
                          photoVersion:
                              care.data[expert
                                  ? 'patient_photo_version'
                                  : 'expert_photo_version'],
                          symbol: expert ? care.avatar : null,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                expert ? care.patient : care.clinic,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                expert ? care.clinic : care.expert,
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (care.unread > 0)
                          Badge(
                            label: Text('${care.unread}'),
                            child: const Icon(
                              Icons.chat_bubble_outline,
                              size: 20,
                            ),
                          ),
                        const SizedBox(width: 16),
                        const Icon(Icons.arrow_forward, color: teal, size: 19),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            state.refreshedAt == null
                ? 'Henüz sunucuyla eşitlenmedi.'
                : 'Son yenileme ${DateFormat.Hm().format(state.refreshedAt!)} · Otomatik yenileme açık',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
