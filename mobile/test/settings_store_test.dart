import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tampt/data/settings_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('penghapusan menunggu autosave yang sudah mulai', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final settings = SettingsStore(preferences);
    addTearDown(settings.dispose);

    await Future.wait([
      settings.setHomeDraft('Draf sebelum penghapusan'),
      settings.clearHomeDraft(),
    ]);

    await preferences.reload();
    expect(preferences.containsKey('home_draft'), isFalse);
    expect(settings.homeDraft, isEmpty);
  });

  test(
    'ketikan setelah penghapusan tetap ada meski kembali ke teks yang sama',
    () async {
      const draft = 'Draf latihan SQL';
      SharedPreferences.setMockInitialValues({'home_draft': draft});
      final preferences = await SharedPreferences.getInstance();
      final settings = SettingsStore(preferences);
      addTearDown(settings.dispose);

      await Future.wait([
        settings.clearHomeDraft(),
        settings.setHomeDraft('Draf latihan graf'),
        settings.setHomeDraft(draft),
      ]);

      await preferences.reload();
      expect(preferences.getString('home_draft'), draft);
      expect(settings.homeDraft, draft);
    },
  );

  test('kenaikan versi pemberitahuan data meminta persetujuan ulang', () async {
    SharedPreferences.setMockInitialValues({'notice_version': 1});
    final preferences = await SharedPreferences.getInstance();

    final v1 = SettingsStore(preferences, requiredNoticeVersion: 1);
    addTearDown(v1.dispose);
    expect(v1.acceptedNoticeVersion, 1);
    expect(v1.noticeAccepted, isTrue);

    final v2 = SettingsStore(preferences, requiredNoticeVersion: 2);
    addTearDown(v2.dispose);
    expect(v2.noticeAccepted, isFalse);

    await v2.acceptNotice();
    expect(v2.acceptedNoticeVersion, 2);
    expect(v2.noticeAccepted, isTrue);
    expect(preferences.getInt('notice_version'), 2);
  });
}
