import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import '../domain/models.dart';
import '../state/workspace.dart';
import 'account_email_dialog.dart';
import 'account_sessions_dialog.dart';
import 'clinic_team_screen.dart';
import 'theme.dart';
import 'person_avatar.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(), height = TextEditingController();
  String avatar = 'leaf';
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final account = context.read<Workspace>().account!;
    name.text = account.name;
    height.text = account.height?.toString() ?? '';
    avatar = account.avatar;
  }

  @override
  void dispose() {
    name.dispose();
    height.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    final state = context.read<Workspace>();
    final accountId = state.account!.id;
    try {
      final result = await state.api.request(
        'PUT',
        '/v1/profile',
        body: {
          'name': name.text.trim(),
          'avatar': avatar,
          'height_cm': double.tryParse(height.text.replaceAll(',', '.')),
        },
      );
      if (state.account?.id != accountId || !mounted) return;
      state.account = Account.fromJson(Map<String, dynamic>.from(result));
      await state.refresh();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Profil kaydedildi.')));
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> changePhoto({bool remove = false}) async {
    final state = context.read<Workspace>();
    final accountId = state.account!.id;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (remove) {
        await state.api.request('DELETE', '/v1/profile-photo');
      } else {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['jpg', 'jpeg', 'png'],
        );
        if (file == null || !mounted || state.account?.id != accountId) return;
        final length = await file.length();
        if (length == null || length > 5 * 1024 * 1024) {
          throw Exception('En fazla 5 MB JPEG veya PNG seçin.');
        }
        final bytes = await file.readAsBytes();
        if (!mounted || state.account?.id != accountId) return;
        await state.api.upload('', file.name, bytes, profilePhoto: true);
      }
      final result = await state.api.request('GET', '/v1/auth/me');
      if (!mounted || state.account?.id != accountId) return;
      state.account = Account.fromJson(Map<String, dynamic>.from(result));
      await state.refresh();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> verifyEmail() async {
    final state = context.read<Workspace>();
    final account = state.account!;
    final verified = await showAccountEmailDialog(
      context,
      email: account.email,
      resetPassword: false,
    );
    if (verified == true && mounted && state.account?.id == account.id) {
      await state.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<Workspace>();
    final account = state.account!;
    return ListView(
      padding: const EdgeInsets.all(28),
      children: [
        Text('Profilim', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        Text(account.email, style: const TextStyle(color: muted)),
        if (account.emailVerified)
          const Align(
            alignment: Alignment.centerLeft,
            child: StatusTag('E-posta doğrulandı'),
          )
        else if (!state.isDemo)
          FutureBuilder<bool>(
            future: state.emailActionsAvailable(),
            builder: (context, snapshot) => snapshot.data == true
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: saving ? null : verifyEmail,
                      child: const Text('E-postayı doğrula'),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => showAccountSessions(context),
            icon: const Icon(Icons.devices_outlined, size: 18),
            label: const Text('Açık oturumlar'),
          ),
        ),
        if (state.supportsPhoneNotifications) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: state.notificationActive,
            onChanged: state.notificationBusy || !state.notificationAvailable
                ? null
                : state.setPhoneNotifications,
            title: const Text('Telefon bildirimleri'),
            subtitle: Text(
              state.notificationBusy
                  ? 'Bildirim ayarı kontrol ediliyor.'
                  : !state.notificationAvailable
                  ? 'Bildirim hizmeti şu anda kullanılamıyor.'
                  : 'Yeni mesaj ve dosyalar geldiğinde cihazımda uyarı göster.',
            ),
          ),
          if (state.notificationError != null)
            Text(
              state.notificationError!,
              style: const TextStyle(color: Colors.red),
            ),
          if (!state.notificationAvailable || state.notificationError != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: state.notificationBusy
                    ? null
                    : state.refreshPhoneNotifications,
                icon: const Icon(Icons.refresh),
                label: const Text('Bildirim ayarını yenile'),
              ),
            ),
        ],
        const SizedBox(height: 28),
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: Panel(
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: PersonAvatar(
                        name: account.name,
                        userId: account.id,
                        photoVersion: account.photoVersion,
                        symbol: avatar,
                        size: 70,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: saving ? null : changePhoto,
                          icon: const Icon(
                            Icons.add_a_photo_outlined,
                            size: 18,
                          ),
                          label: const Text('Fotoğraf seç'),
                        ),
                        if (account.photoVersion != null)
                          TextButton(
                            onPressed: saving
                                ? null
                                : () => changePhoto(remove: true),
                            child: const Text('Fotoğrafı kaldır'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'İsteğe bağlı · JPEG veya PNG, en fazla 5 MB. Onaylı takip ekibinize görünür.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Profil simgesi',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final entry in {
                          'leaf': Icons.eco_outlined,
                          'sun': Icons.wb_sunny_outlined,
                          'wave': Icons.waves,
                          'mountain': Icons.landscape_outlined,
                        }.entries)
                          ChoiceChip(
                            avatar: Icon(entry.value, size: 18),
                            label: Text(
                              {
                                'leaf': 'Yaprak',
                                'sun': 'Güneş',
                                'wave': 'Dalga',
                                'mountain': 'Dağ',
                              }[entry.key]!,
                            ),
                            selected: avatar == entry.key,
                            onSelected: (_) =>
                                setState(() => avatar = entry.key),
                          ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    TextFormField(
                      controller: name,
                      maxLength: 100,
                      decoration: const InputDecoration(labelText: 'Ad soyad'),
                      validator: (value) => (value?.trim().length ?? 0) < 2
                          ? 'Ad soyad girin.'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    if (!account.isExpert) ...[
                      TextFormField(
                        controller: height,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Boy / cm',
                          helperText:
                              'İsteğe bağlı. Onaylı takip uzmanlarınıza görünür.',
                        ),
                        validator: (value) {
                          if (value?.trim().isEmpty != false) return null;
                          final number = double.tryParse(
                            value!.replaceAll(',', '.'),
                          );
                          return number == null ||
                                  !number.isFinite ||
                                  number <= 0 ||
                                  number > 300
                              ? 'Boy bilgisini kontrol edin.'
                              : null;
                        },
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (error != null) ...[
                      Text(
                        error!,
                        style: const TextStyle(color: Color(0xffa33a32)),
                      ),
                      const SizedBox(height: 16),
                    ],
                    FilledButton(
                      onPressed: saving ? null : save,
                      child: Text(
                        saving ? 'Kaydediliyor…' : 'Değişiklikleri kaydet',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 28),
        const Text(
          'Kilo ve muayene ölçümleri ilgili klinik takibinde tarihli olarak tutulur.',
          style: TextStyle(color: muted),
        ),
        if (account.isExpert)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_add_alt_1_outlined),
            title: const Text('Klinik davetini kabul et'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showExistingExpertInvite(context),
          ),
        for (final clinic in state.clinics.where(
          (clinic) => clinic['specialty'] == 'physiotherapy',
        ))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.groups_outlined),
            title: Text(clinic['name'] as String),
            subtitle: Text(
              clinic['is_owner'] == true
                  ? 'Ekip ve hasta katılımı'
                  : 'Hasta katılımı',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => ClinicTeamScreen(clinic: clinic),
              ),
            ),
          ),
        const SizedBox(height: 28),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => state.signOut(),
            icon: const Icon(Icons.logout),
            label: const Text('Hesabımdan çıkış yap'),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'E-FTR',
              applicationVersion: '0.1.0',
            ),
            child: const Text('Açık kaynak lisansları'),
          ),
        ),
      ],
    );
  }
}
