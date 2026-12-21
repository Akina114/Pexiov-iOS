import Foundation
import PexiovCore

/// 全部偏好键名的唯一出处（对齐 Android 原版 `data/PrefsKeys.kt`）。
/// Android 用多份 SharedPreferences 文件，iOS 映射为 UserDefaults 键前缀；令牌与 AI Key 存 Keychain。
enum PrefsKeys {
    // ── app_settings ──────────────────────────────────────────
    static let masterImage = "master_image"
    static let haptic = "haptic"
    static let r18Enabled = "r18_enabled"
    static let r18gEnabled = "r18g_enabled"
    static let showAi = "show_ai"
    static let renameOnSave = "rename_on_save"
    static let saveByType = "save_by_type"
    static let muteRules = "mute_rules_items"
    static let tagFavorites = "tag_favorites_items"
    static let historyEntries = "history_entries"
    static let gridColumns = "grid_columns"
    static let gridRowScale = "grid_row_scale"
    static let minBookmarks = "min_bookmarks"
    static let minViews = "min_views"
    static let searchSort = "search_sort"
    static let searchPeriod = "search_period"
    static let popularSearch = "popular_search"
    static let appMaterial = "app_material"
    static let darkTheme = "dark_theme"
    static let readMode = "read_mode"
    static let legacyMaterialLevel = "material_level"
    static let tabletSidebarExpanded = "tablet_nav_sidebar_expanded"
    static let tabletTopBarMode = "tablet_nav_top_bar_mode"

    // ── pixiv_auth（非敏感的用户资料；令牌在 Keychain） ─────────
    static let userName = "user_name"
    static let userId = "user_id"
    static let isPremium = "is_premium"
    static let accountHandle = "account_handle"
    static let accountVerified = "account_verified"
    static let accountRating = "account_rating"
    static let accountLoginMethod = "account_login_method"
    static let userAvatar = "user_avatar"

    // ── pixiv_favorites / search_history ──────────────────────
    static let favoritesItems = "pixiv_favorites_items"
    static let bookmarkCopies = "pixiv_bookmark_copies"
    static let bookmarkUnconfirmed = "pixiv_bookmark_unconfirmed"
    static let searchHistoryItems = "search_history_items"
    static let seriesEntries = "series_entries_v1"

    // ── AI 翻译（Key 在 Keychain，其余在 UserDefaults） ──────────
    static let aiEnabled = "ai_translate_enabled"
    static let aiEndpoint = "ai_translate_endpoint"
    static let aiModel = "ai_translate_model"
    static let aiTarget = "ai_translate_target"
    static let aiNoThinking = "ai_translate_no_thinking"
    static let aiEngine = "ai_translate_engine"
    static let aiSecondEndpoint = "ai_translate_endpoint_2"
    static let aiSecondModel = "ai_translate_model_2"
    static let aiOllamaEndpoint = "ai_translate_ollama_endpoint"
    static let aiOllamaModel = "ai_translate_ollama_model"
    static let translationRules = "translation_rules"
    static let translationRulesEnabled = "translation_rules_enabled"

    // ── Keychain 账号 ─────────────────────────────────────────
    static let kcAccessToken = "pixiv_access_token"
    static let kcRefreshToken = "pixiv_refresh_token"
    static let kcExpiresAt = "pixiv_expires_at"
    static let kcAccountEmail = "pixiv_account_email"
    static let kcAiApiKey = "ai_translate_key"
    static let kcAiSecondKey = "ai_translate_key_2"
    static let kcAiOllamaKey = "ai_translate_key_ollama"
}
