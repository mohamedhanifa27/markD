import 'package:shared_preferences/shared_preferences.dart';

class PreferencesService {
  PreferencesService._();

  static final PreferencesService instance = PreferencesService._();

  static const _keyGeminiApiKey = 'gemini_api_key';
  static const _keyLastReconciledDate = 'last_reconciled_date';
  static const _keyOnboardingDone = 'onboarding_done';

  Future<String> getGeminiApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyGeminiApiKey) ?? '';
  }

  Future<void> setGeminiApiKey(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyGeminiApiKey, value.trim());
  }

  Future<String?> getLastReconciledDate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLastReconciledDate);
  }

  Future<void> setLastReconciledDate(String ymd) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLastReconciledDate, ymd);
  }

  Future<bool> isOnboardingDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyOnboardingDone) ?? false;
  }

  Future<void> setOnboardingDone(bool done) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyOnboardingDone, done);
  }
}
