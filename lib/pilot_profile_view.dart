import 'package:flutter/material.dart';

import 'app_language.dart';
import 'app_shell.dart';
import 'pilot_backend.dart';
import 'pilot_profile.dart';
import 'playtest_theme.dart';

IconData pilotAvatarIcon(PilotAvatar avatar) => switch (avatar) {
  PilotAvatar.wave => Icons.waves,
  PilotAvatar.leaf => Icons.eco_outlined,
  PilotAvatar.train => Icons.train_outlined,
};

String _avatarLabel(PilotAvatar avatar, AppLanguage language) =>
    switch (avatar) {
      PilotAvatar.wave => language.text('Waves', 'Ombak'),
      PilotAvatar.leaf => language.text('Leaf', 'Daun'),
      PilotAvatar.train => language.text('Train', 'Kereta'),
    };

class PilotGuide extends StatelessWidget {
  const PilotGuide({super.key, required this.language});

  final AppLanguage language;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        language.text(
          'Open an invited topic and start in Talk. Ask a question, share an observation, or suggest an idea.',
          'Buka topik undangan dan mulai di Diskusi. Ajukan pertanyaan, bagikan pengamatan, atau usulkan ide.',
        ),
      ),
      const SizedBox(height: 8),
      Text(
        language.text(
          'In Living Map, + means two factors change in the same direction. The − sign means opposite directions.',
          'Di Peta Hidup, + berarti dua faktor berubah searah. Tanda − berarti arahnya berlawanan.',
        ),
      ),
      const SizedBox(height: 8),
      Text(
        language.text(
          'A steward reviews draft changes. Check the cited posts and uncertainty before deciding what you agree with.',
          'Peninjau memeriksa usulan perubahan. Baca kiriman sumber dan ketidakpastiannya sebelum memutuskan apa yang kamu setujui.',
        ),
      ),
    ],
  );
}

class PilotNotice extends StatelessWidget {
  const PilotNotice({super.key, required this.language});

  final AppLanguage language;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        language.text(
          'This invite-only pilot is for testing with made-up discussions. Use a nickname and keep personal details out of your profile and posts.',
          'Pilot khusus undangan ini untuk pengujian dengan diskusi rekaan. Gunakan nama panggilan dan hindari informasi pribadi di profil serta kiriman.',
        ),
      ),
      const SizedBox(height: 8),
      Text(
        language.text(
          'Invited members can read posts in their topics. If you request an AI draft, the selected posts may be sent to the configured AI service.',
          'Anggota undangan dapat membaca kiriman di topik mereka. Jika kamu meminta draf AI, kiriman yang dipilih dapat dikirim ke layanan AI yang dikonfigurasi.',
        ),
      ),
      const SizedBox(height: 8),
      Text(
        language.text(
          'Your account stores your nickname, avatar, language, and when you acknowledged this notice. The app shows your profile only to you. Pilot operators manage access.',
          'Akunmu menyimpan nama panggilan, avatar, bahasa, dan waktu kamu membaca pemberitahuan ini. Aplikasi menampilkan profil ini hanya untukmu. Pengelola pilot mengatur akses.',
        ),
      ),
      const SizedBox(height: 8),
      Text(
        language.text(
          'Use respectful language. Discuss ideas without attacking other players.',
          'Gunakan bahasa yang sopan. Bahas gagasan tanpa menyerang pemain lain.',
        ),
      ),
      const SizedBox(height: 12),
      Text(
        language.text(
          'Draft pilot notice · version 1',
          'Draf pemberitahuan pilot · versi 1',
        ),
        style: const TextStyle(color: textMuted),
      ),
    ],
  );
}

class PilotProfileForm extends StatefulWidget {
  const PilotProfileForm({
    super.key,
    required this.backend,
    required this.onSaved,
    this.profile,
    this.onSignOut,
    this.defaultLanguage = AppLanguage.english,
  });

  final PilotBackend backend;
  final ValueChanged<PilotProfile> onSaved;
  final PilotProfile? profile;
  final VoidCallback? onSignOut;
  final AppLanguage defaultLanguage;

  @override
  State<PilotProfileForm> createState() => _PilotProfileFormState();
}

class _PilotProfileFormState extends State<PilotProfileForm> {
  final _form = GlobalKey<FormState>();
  final _nameField = GlobalKey();
  late final _name = TextEditingController(text: widget.profile?.displayName);
  late var _avatar = widget.profile?.avatar ?? PilotAvatar.wave;
  late var _language = widget.profile?.language ?? widget.defaultLanguage;
  bool _acknowledged = false;
  bool _saving = false;
  String? _error;

  bool get _needsNotice => widget.profile?.needsAcknowledgement ?? true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_form.currentState!.validate()) {
      await Scrollable.ensureVisible(
        _nameField.currentContext!,
        duration: const Duration(milliseconds: 200),
      );
      return;
    }
    if (_needsNotice && !_acknowledged) {
      setState(
        () => _error = _language.text(
          'Read and acknowledge the pilot notice before continuing.',
          'Baca dan centang pemberitahuan pilot sebelum melanjutkan.',
        ),
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.backend.saveProfile(
        _name.text.trim(),
        _avatar,
        _language,
        pilotNoticeVersion,
      );
      if (mounted) widget.onSaved(saved);
    } catch (_) {
      if (mounted)
        setState(
          () => _error = _language.text(
            'Could not save your profile. Try again.',
            'Profil belum tersimpan. Coba lagi.',
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _language.text;
    final heading = _needsNotice
        ? t('Set up your pilot profile', 'Siapkan profil pilot')
        : t('Edit profile', 'Ubah profil');
    return Scaffold(
      appBar: ngobrolAppBar(
        mode: PlayMode.pilot,
        language: _language,
        title: heading,
      ),
      body: SafeArea(
        child: PlaytestFrame(
          child: Form(
            key: _form,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<AppLanguage>(
                    initialValue: _language,
                    decoration: InputDecoration(
                      labelText: t('Language', 'Bahasa'),
                    ),
                    items: [
                      for (final language in AppLanguage.values)
                        DropdownMenuItem(
                          value: language,
                          child: Text(language.label),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) {
                            if (value != null)
                              setState(() {
                                _language = value;
                                _error = null;
                              });
                          },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: _nameField,
                    controller: _name,
                    enabled: !_saving,
                    maxLength: 32,
                    decoration: InputDecoration(
                      labelText: t('Display name', 'Nama tampilan'),
                      helperText: t(
                        'Use a nickname.',
                        'Gunakan nama panggilan.',
                      ),
                    ),
                    validator: (value) =>
                        isPilotDisplayName(value?.trim() ?? '')
                        ? null
                        : t(
                            'Use 2–32 characters with at least one letter. Avoid contact details and symbols.',
                            'Pakai 2–32 karakter dengan minimal satu huruf. Hindari detail kontak dan simbol.',
                          ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t('Avatar', 'Avatar'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final avatar in PilotAvatar.values)
                        ChoiceChip(
                          avatar: Icon(pilotAvatarIcon(avatar), size: 18),
                          label: Text(_avatarLabel(avatar, _language)),
                          selected: _avatar == avatar,
                          onSelected: _saving
                              ? null
                              : (_) => setState(() => _avatar = avatar),
                        ),
                    ],
                  ),
                  if (_needsNotice) ...[
                    const SizedBox(height: 16),
                    GamePanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t('How to play', 'Cara bermain'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          PilotGuide(language: _language),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    GamePanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t(
                              'Privacy and pilot rules',
                              'Privasi dan aturan pilot',
                            ),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          PilotNotice(language: _language),
                          const SizedBox(height: 8),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: _acknowledged,
                            onChanged: _saving
                                ? null
                                : (checked) => setState(() {
                                    _acknowledged = checked ?? false;
                                    _error = null;
                                  }),
                            title: Text(
                              t(
                                'I have read the pilot notice and rules.',
                                'Saya sudah membaca pemberitahuan dan aturan pilot.',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_error case final error?)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(error, style: const TextStyle(color: gold)),
                      ),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(
                      _saving
                          ? t('Saving…', 'Menyimpan…')
                          : _needsNotice
                          ? t('Start exploring', 'Mulai menjelajah')
                          : t('Save profile', 'Simpan profil'),
                    ),
                  ),
                  if (widget.onSignOut case final signOut?)
                    TextButton(
                      onPressed: _saving ? null : signOut,
                      child: Text(t('Sign out', 'Keluar')),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
