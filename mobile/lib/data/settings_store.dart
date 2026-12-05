import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'models.dart';

/// Pengaturan lokal: ID instalasi acak, versi pemberitahuan data, tema, dan pilihan bawaan beranda.
class SettingsStore extends ChangeNotifier {
  SettingsStore(
    this._prefs, {
    this.requiredNoticeVersion = currentNoticeVersion,
  }) : _homeDraft = _prefs.getString(_homeDraftKey) ?? '';

  final SharedPreferences _prefs;
  static const _homeDraftKey = 'home_draft';
  String _homeDraft;
  int _draftRevision = 0;
  Future<void> _draftWrites = Future.value();

  /// Naikkan bila isi pemberitahuan data berubah, agar ditampilkan ulang (UC-12).
  static const currentNoticeVersion = 1;

  /// Versi pemberitahuan yang wajib disetujui pada instans ini (dapat disuntikkan saat uji kenaikan versi).
  final int requiredNoticeVersion;

  static Future<SettingsStore> load({int requiredNoticeVersion = currentNoticeVersion}) async =>
      SettingsStore(await SharedPreferences.getInstance(), requiredNoticeVersion: requiredNoticeVersion);

  String get installId {
    var id = _prefs.getString('install_id');
    if (id == null) {
      id = const Uuid().v4();
      _prefs.setString('install_id', id);
    }
    return id;
  }

  int get acceptedNoticeVersion => _prefs.getInt('notice_version') ?? 0;
  bool get noticeAccepted => acceptedNoticeVersion >= requiredNoticeVersion;
  Future<void> acceptNotice() async {
    await _prefs.setInt('notice_version', requiredNoticeVersion);
    notifyListeners();
  }

  ThemeMode get themeMode => switch (_prefs.getString('theme_mode')) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
  Future<void> setThemeMode(ThemeMode m) async {
    await _prefs.setString('theme_mode', m.name);
    notifyListeners();
  }

  Purpose get homePurpose => Purpose.fromWire(_prefs.getString('home_purpose'));
  Depth get homeDepth => Depth.fromWire(_prefs.getString('home_depth'));
  Future<void> setHomeOptions({Purpose? purpose, Depth? depth}) async {
    if (purpose != null) await _prefs.setString('home_purpose', purpose.wire);
    if (depth != null) await _prefs.setString('home_depth', depth.wire);
    notifyListeners();
  }

  String get homeDraft => _homeDraft;

  Future<void> setHomeDraft(String text) {
    if (_homeDraft == text) return Future.value();
    _homeDraft = text;
    _draftRevision++;
    return _queueDraftWrite(() => _prefs.setString(_homeDraftKey, text));
  }

  Future<void> clearHomeDraft() {
    final revision = _draftRevision;
    return _queueDraftWrite(() async {
      if (!await _prefs.remove(_homeDraftKey)) {
        throw StateError('Gagal menghapus draf Beranda.');
      }
      // Ketikan baru yang sudah masuk antrean tetap disimpan sesudah penghapusan.
      if (_draftRevision != revision) return;
      _homeDraft = '';
      notifyListeners();
    });
  }

  Future<void> _queueDraftWrite(Future<void> Function() write) {
    final next = _draftWrites.then((_) => write());
    // Penghapusan tetap bisa dicoba setelah autosave sebelumnya gagal.
    _draftWrites = next.onError((_, _) {});
    return next;
  }
}
