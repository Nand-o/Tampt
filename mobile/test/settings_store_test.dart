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
}
