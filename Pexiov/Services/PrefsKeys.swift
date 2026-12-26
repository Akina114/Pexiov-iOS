import Foundation
import PexiovCore

/// 全部偏好键名的唯一出处（对齐 Android 原版 `data/PrefsKeys.kt`）。
/// Android 用多份 SharedPreferences 文件，iOS 映射为 UserDefaults 键前缀；令牌与 AI Key 存 Keychain。
enum PrefsKeys {
    // ── app_settings ──────────────────────────────────────────
    static let masterImage = "master_image"
    static let haptic = "haptic"
    static let autoUpdateCheck = "auto_update_check"
    static let startTab = "start_tab"
    static let guideState = "guide_state"
    static let r18Enabled = "r18_enabled"
    static let r18gEnabled = "r18g_enabled"
    static let onlyR18 = "only_r18"
    static let showAi = "show_ai"
    static let detailCommentsCollapsed = "detail_comments_collapsed"
    static let readerTranslationMode = "reader_translation_mode"
    static let novelBookmarks = "novel_bookmarks"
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
    static let appLanguage = LanguageSettings.storageKey
    static let themeMode = "theme_mode"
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
    static let privateBookmarkCopies = "pixiv_private_bookmark_copies"
    static let bookmarkUnconfirmed = "pixiv_bookmark_unconfirmed"
    /// 登录后自动把本地星标补存为 pixiv 私密收藏。
    static let autoSyncFavorites = "auto_sync_favorites"
    /// 尚未同步到 pixiv 的本地星标 id 列表。
    static let favoritesPendingUpload = "pixiv_favorites_pending_upload"
    static let searchHistoryItems = "search_history_items"
    static let seriesEntries = "series_entries_v1"
    static let novelFavorites = "novel_favorites"
    /// 标签词条简介的译文缓存（键为 语言 + 原文 的摘要）。
    static let tagTranslations = "tag_translations"
    static let novelReaderStyle = "novel_reader_style"
    static let feedShowShelf = "feed_show_shelf"
    static let feedShowUsers = "feed_show_users"
    static let feedShowNew = "feed_show_new"
    static let feedColumns = "feed_columns"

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

    // ── 通知管理（pixiv_notify） ────────────────────────────────
    static let followNotify = "follow_notify"
    static let seriesNotify = "series_notify"
    static let pixivisionNotify = "pixivision_notify"
    static let downloadNotify = "download_notify"
    static let updateNotify = "update_notify"
    static let notifyWifiOnly = "notify_wifi_only"
    static let notifyQuietHours = "notify_quiet_hours"
    static let notifyInterval = "notify_interval"
    static let followSeenWorks = "follow_notify_seen"
    static let followLastCheck = "follow_notify_last_check"
    static let seriesLastCheck = "series_notify_last_check"
    static let pixivisionLastCheck = "pixivision_notify_last_check"
    static let pixivisionSeen = "pixivision_notify_seen"
    static let updateLastCheck = "update_notify_last_check"
    static let notifiedUpdateVersion = "update_notify_version"

    // ── Keychain 账号 ─────────────────────────────────────────
    static let kcAccessToken = "pixiv_access_token"
    static let kcRefreshToken = "pixiv_refresh_token"
    static let kcExpiresAt = "pixiv_expires_at"
    static let kcAccountEmail = "pixiv_account_email"
    static let kcWebCookies = "pixiv_web_cookies"
    static let kcAiApiKey = "ai_translate_key"
    static let kcAiSecondKey = "ai_translate_key_2"
    static let kcAiOllamaKey = "ai_translate_key_ollama"
}
