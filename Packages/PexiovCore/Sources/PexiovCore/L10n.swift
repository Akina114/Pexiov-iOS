import Foundation

/// 编译期强类型本地化符号表（与 `Localizable.xcstrings` 中的语义化 key 1:1 对应）。
/// 所有属性与方法实时绑定 `LanguageSettings.shared`，支持应用内即时热切换与原生 CLDR 复数。
/// 由 `scripts/gen_l10n.py` 根据 `Localizable.xcstrings` 生成，请勿手动编辑。
public enum L10n {
    public static func aboutCurrentV(_ arg0: String) -> String { I18n.f("about.current_v", arg0) }
    public static func aboutCurrentV(_ arg0: Int) -> String { I18n.f("about.current_v", arg0) }
    public static func aboutCurrentV(_ arg0: Int64) -> String { I18n.f("about.current_v", arg0) }
    public static var aboutDataSource: String { I18n.t("about.data_source") }
    public static var aboutIconDesign: String { I18n.t("about.icon_design") }
    public static var aboutIosPortRepository: String { I18n.t("about.ios_port_repository") }
    public static var aboutLicense: String { I18n.t("about.license") }
    public static func aboutNewVersionAvailableCurrentV(_ arg0: String, _ arg1: String) -> String { I18n.f("about.new_version_available_current_v", arg0, arg1) }
    public static func aboutNewVersionAvailableCurrentV2(_ arg0: String, _ arg1: String, _ arg2: String) -> String { I18n.f("about.new_version_available_current_v_2", arg0, arg1, arg2) }
    public static var aboutOk: String { I18n.t("about.ok") }
    public static var aboutOpenDownloadPage: String { I18n.t("about.open_download_page") }
    public static var aboutOriginalRepoAndroid: String { I18n.t("about.original_repo_android") }
    public static var aboutSpecialThanks: String { I18n.t("about.special_thanks") }
    public static var aboutUiTweaksLandscapeSupport: String { I18n.t("about.ui_tweaks_landscape_support") }
    public static func aboutUpdateCheckFailed(_ arg0: String) -> String { I18n.f("about.update_check_failed", arg0) }
    public static func aboutUpdateCheckFailed(_ arg0: Int) -> String { I18n.f("about.update_check_failed", arg0) }
    public static func aboutUpdateCheckFailed(_ arg0: Int64) -> String { I18n.f("about.update_check_failed", arg0) }
    public static func aboutYouReOnTheLatest(_ arg0: String) -> String { I18n.f("about.you_re_on_the_latest", arg0) }
    public static func aboutYouReOnTheLatest(_ arg0: Int) -> String { I18n.f("about.you_re_on_the_latest", arg0) }
    public static func aboutYouReOnTheLatest(_ arg0: Int64) -> String { I18n.f("about.you_re_on_the_latest", arg0) }
    public static var accountAccount: String { I18n.t("account.account") }
    public static var accountAccountDetails: String { I18n.t("account.account_details") }
    public static var accountAllAges: String { I18n.t("account.all_ages") }
    public static var accountCommentsStampsCloudFollowingAnd: String { I18n.t("account.comments_stamps_cloud_following_and") }
    public static var accountContentRating: String { I18n.t("account.content_rating") }
    public static var accountCopiedPutItSomewhereSafe: String { I18n.t("account.copied_put_it_somewhere_safe") }
    public static var accountCopy: String { I18n.t("account.copy") }
    public static var accountCredentialExpires: String { I18n.t("account.credential_expires") }
    public static var accountCurrentStatus: String { I18n.t("account.current_status") }
    public static var accountDisplayName: String { I18n.t("account.display_name") }
    public static var accountEmail: String { I18n.t("account.email") }
    public static var accountEmailVerification: String { I18n.t("account.email_verification") }
    public static var accountEnterTheCompleteRefreshToken: String { I18n.t("account.enter_the_complete_refresh_token") }
    public static var accountExportToken: String { I18n.t("account.export_token") }
    public static var accountFailedToReadAccountViewing: String { I18n.t("account.failed_to_read_account_viewing") }
    public static var accountFetchAFreshCredential: String { I18n.t("account.fetch_a_fresh_credential") }
    public static var accountFreeUser: String { I18n.t("account.free_user") }
    public static var accountHide: String { I18n.t("account.hide") }
    public static var accountIfTheTokenFeelsStale: String { I18n.t("account.if_the_token_feels_stale") }
    public static var accountJustPasteTheTokenNo: String { I18n.t("account.just_paste_the_token_no") }
    public static var accountMembership: String { I18n.t("account.membership") }
    public static var accountMyWorks: String { I18n.t("account.my_works") }
    public static var accountNoPublicIllustrationsYet: String { I18n.t("account.no_public_illustrations_yet") }
    public static var accountNotProvided: String { I18n.t("account.not_provided") }
    public static var accountNotVerified: String { I18n.t("account.not_verified") }
    public static var accountOpenProfileInBrowser: String { I18n.t("account.open_profile_in_browser") }
    public static var accountPeekOrCopyItFor: String { I18n.t("account.peek_or_copy_it_for") }
    public static var accountPixivPremium: String { I18n.t("account.pixiv_premium") }
    public static var accountRecheckWhetherTheCookieIs: String { I18n.t("account.recheck_whether_the_cookie_is") }
    public static var accountRefreshWebLoginState: String { I18n.t("account.refresh_web_login_state") }
    public static var accountShow: String { I18n.t("account.show") }
    public static var accountSignInFailedCheckYour: String { I18n.t("account.sign_in_failed_check_your") }
    public static var accountSignInMethod: String { I18n.t("account.sign_in_method") }
    public static var accountSignInViaInApp: String { I18n.t("account.sign_in_via_in_app") }
    public static var accountSignInViaWebAgain: String { I18n.t("account.sign_in_via_web_again") }
    public static var accountSignInWithARefresh: String { I18n.t("account.sign_in_with_a_refresh") }
    public static var accountSigningIn: String { I18n.t("account.signing_in") }
    public static var accountSwapFailedTheOldOne: String { I18n.t("account.swap_failed_the_old_one") }
    public static var accountSwappedNewCredentialInPlace: String { I18n.t("account.swapped_new_credential_in_place") }
    public static var accountSwappingTheCredential: String { I18n.t("account.swapping_the_credential") }
    public static var accountThisTokenGetsYouIn: String { I18n.t("account.this_token_gets_you_in") }
    public static var accountTokenUnavailableSignInAgain: String { I18n.t("account.token_unavailable_sign_in_again") }
    public static var accountUnknown: String { I18n.t("account.unknown") }
    public static var accountUsername: String { I18n.t("account.username") }
    public static var accountVerified: String { I18n.t("account.verified") }
    public static var accountWebLoginState: String { I18n.t("account.web_login_state") }
    public static var accountWebSignIn: String { I18n.t("account.web_sign_in") }
    public static var aiApiKeyOptional: String { I18n.t("ai.api_key_optional") }
    public static var aiAskTheServiceToTurn: String { I18n.t("ai.ask_the_service_to_turn") }
    public static var aiAuthenticationFailed: String { I18n.t("ai.authentication_failed") }
    public static var aiCache: String { I18n.t("ai.cache") }
    public static var aiCanceled: String { I18n.t("ai.canceled") }
    public static var aiChangingTheUrlClearsThe: String { I18n.t("ai.changing_the_url_clears_the") }
    public static var aiChooseAUtf8Plain: String { I18n.t("ai.choose_a_utf_8_plain") }
    public static var aiClearTranslationCache: String { I18n.t("ai.clear_translation_cache") }
    public static var aiCompatibleService1: String { I18n.t("ai.compatible_service_1") }
    public static var aiCompatibleService2: String { I18n.t("ai.compatible_service_2") }
    public static var aiConfigure: String { I18n.t("ai.configure") }
    public static var aiConnection: String { I18n.t("ai.connection") }
    public static var aiContentFiltered: String { I18n.t("ai.content_filtered") }
    public static var aiCouldnTReadTheDsh: String { I18n.t("ai.couldn_t_read_the_dsh") }
    public static var aiCouldnTReadTheFile: String { I18n.t("ai.couldn_t_read_the_file") }
    public static var aiCurrentService: String { I18n.t("ai.current_service") }
    public static var aiDeleteCachedNovelTranslationsAnd: String { I18n.t("ai.delete_cached_novel_translations_and") }
    public static var aiDraftImportedReviewThenEnable: String { I18n.t("ai.draft_imported_review_then_enable") }
    public static var aiDraftUnsaved: String { I18n.t("ai.draft_unsaved") }
    public static var aiEnable: String { I18n.t("ai.enable") }
    public static var aiEnterTheApiKeyFor: String { I18n.t("ai.enter_the_api_key_for") }
    public static func aiFetchFailed(_ arg0: String) -> String { I18n.f("ai.fetch_failed", arg0) }
    public static func aiFetchFailed(_ arg0: Int) -> String { I18n.f("ai.fetch_failed", arg0) }
    public static func aiFetchFailed(_ arg0: Int64) -> String { I18n.f("ai.fetch_failed", arg0) }
    public static var aiFetchModels: String { I18n.t("ai.fetch_models") }
    public static var aiFetching: String { I18n.t("ai.fetching") }
    public static func aiFetchingModelsFor(_ arg0: String) -> String { I18n.f("ai.fetching_models_for", arg0) }
    public static func aiFetchingModelsFor(_ arg0: Int) -> String { I18n.f("ai.fetching_models_for", arg0) }
    public static func aiFetchingModelsFor(_ arg0: Int64) -> String { I18n.f("ai.fetching_models_for", arg0) }
    public static var aiFileTooLargeShortenThe: String { I18n.t("ai.file_too_large_shorten_the") }
    public static var aiHideKey: String { I18n.t("ai.hide_key") }
    public static var aiImportFile: String { I18n.t("ai.import_file") }
    public static var aiImportPromptInjectMdOr: String { I18n.t("ai.import_prompt_inject_md_or") }
    public static var aiIncompleteReply: String { I18n.t("ai.incomplete_reply") }
    public static var aiInsertExample: String { I18n.t("ai.insert_example") }
    public static var aiInvalidApiKeyFormat: String { I18n.t("ai.invalid_api_key_format") }
    public static var aiInvalidParagraphNumber: String { I18n.t("ai.invalid_paragraph_number") }
    public static var aiInvalidRulesFormat: String { I18n.t("ai.invalid_rules_format") }
    public static var aiInvalidTranslationFormat: String { I18n.t("ai.invalid_translation_format") }
    public static var aiLanguageAndTranslationRulesAre: String { I18n.t("ai.language_and_translation_rules_are") }
    public static var aiLanguageUsedForTranslations: String { I18n.t("ai.language_used_for_translations") }
    public static var aiLocalOllamaService: String { I18n.t("ai.local_ollama_service") }
    public static var aiModelFetchingUsesTheCurrent: String { I18n.t("ai.model_fetching_uses_the_current") }
    public static var aiModelId: String { I18n.t("ai.model_id") }
    public static var aiModels: String { I18n.t("ai.models") }
    public static var aiNetworkInterrupted: String { I18n.t("ai.network_interrupted") }
    public static var aiNoDshPurgePromptFound: String { I18n.t("ai.no_dsh_purge_prompt_found") }
    public static var aiNoThinkingFaster: String { I18n.t("ai.no_thinking_faster") }
    public static var aiNoTranslationInResponse: String { I18n.t("ai.no_translation_in_response") }
    public static var aiNoTranslationRulesFoundIn: String { I18n.t("ai.no_translation_rules_found_in") }
    public static var aiOnceEnabledAndSavedEach: String { I18n.t("ai.once_enabled_and_saved_each") }
    public static var aiPreserveEachCharacterSTone: String { I18n.t("ai.preserve_each_character_s_tone") }
    public static var aiRateLimited: String { I18n.t("ai.rate_limited") }
    public static var aiReading: String { I18n.t("ai.reading") }
    public static func aiRulesExceedCharacters(_ count: Int) -> String { I18n.f("ai.rules_exceed_characters", count) }
    public static func aiRulesExceedCharacters(_ count: Int64) -> String { I18n.f("ai.rules_exceed_characters", count) }
    public static var aiSave: String { I18n.t("ai.save") }
    public static var aiSaveRules: String { I18n.t("ai.save_rules") }
    public static func aiSavedAndEnabled(_ arg0: String) -> String { I18n.f("ai.saved_and_enabled", arg0) }
    public static func aiSavedAndEnabled(_ arg0: Int) -> String { I18n.f("ai.saved_and_enabled", arg0) }
    public static func aiSavedAndEnabled(_ arg0: Int64) -> String { I18n.f("ai.saved_and_enabled", arg0) }
    public static var aiSavedAndEnabledTranslationRules: String { I18n.t("ai.saved_and_enabled_translation_rules") }
    public static func aiSavedDisabled(_ arg0: String) -> String { I18n.f("ai.saved_disabled", arg0) }
    public static func aiSavedDisabled(_ arg0: Int) -> String { I18n.f("ai.saved_disabled", arg0) }
    public static func aiSavedDisabled(_ arg0: Int64) -> String { I18n.f("ai.saved_disabled", arg0) }
    public static func aiSavedSetupIncomplete(_ arg0: String) -> String { I18n.f("ai.saved_setup_incomplete", arg0) }
    public static func aiSavedSetupIncomplete(_ arg0: Int) -> String { I18n.f("ai.saved_setup_incomplete", arg0) }
    public static func aiSavedSetupIncomplete(_ arg0: Int64) -> String { I18n.f("ai.saved_setup_incomplete", arg0) }
    public static func aiSavedSetupIncomplete2(_ arg0: String) -> String { I18n.f("ai.saved_setup_incomplete_2", arg0) }
    public static func aiSavedSetupIncomplete2(_ arg0: Int) -> String { I18n.f("ai.saved_setup_incomplete_2", arg0) }
    public static func aiSavedSetupIncomplete2(_ arg0: Int64) -> String { I18n.f("ai.saved_setup_incomplete_2", arg0) }
    public static var aiSavedTranslationIsOff: String { I18n.t("ai.saved_translation_is_off") }
    public static var aiSavedTranslationRulesAreOff: String { I18n.t("ai.saved_translation_rules_are_off") }
    public static var aiServiceError: String { I18n.t("ai.service_error") }
    public static var aiSetUpTheCurrentTranslation: String { I18n.t("ai.set_up_the_current_translation") }
    public static var aiShowKey: String { I18n.t("ai.show_key") }
    public static var aiStartTheOllamaServiceFirst: String { I18n.t("ai.start_the_ollama_service_first") }
    public static var aiSupportsOpenaiCompatibleApisSet: String { I18n.t("ai.supports_openai_compatible_apis_set") }
    public static func aiTapOneToFillIt(_ arg0: String) -> String { I18n.f("ai.tap_one_to_fill_it", arg0) }
    public static func aiTapOneToFillIt(_ arg0: Int) -> String { I18n.f("ai.tap_one_to_fill_it", arg0) }
    public static func aiTapOneToFillIt(_ arg0: Int64) -> String { I18n.f("ai.tap_one_to_fill_it", arg0) }
    public static var aiTargetLanguage: String { I18n.t("ai.target_language") }
    public static var aiTestConnection: String { I18n.t("ai.test_connection") }
    public static func aiTestFailed(_ arg0: String) -> String { I18n.f("ai.test_failed", arg0) }
    public static func aiTestFailed(_ arg0: Int) -> String { I18n.f("ai.test_failed", arg0) }
    public static func aiTestFailed(_ arg0: Int64) -> String { I18n.f("ai.test_failed", arg0) }
    public static func aiTestSucceeded(_ arg0: String, _ arg1: String) -> String { I18n.f("ai.test_succeeded", arg0, arg1) }
    public static func aiTesting(_ arg0: String) -> String { I18n.f("ai.testing", arg0) }
    public static func aiTesting(_ arg0: Int) -> String { I18n.f("ai.testing", arg0) }
    public static func aiTesting(_ arg0: Int64) -> String { I18n.f("ai.testing", arg0) }
    public static var aiTesting2: String { I18n.t("ai.testing_2") }
    public static var aiTheApiReturnedNoModels: String { I18n.t("ai.the_api_returned_no_models") }
    public static var aiThePluginReturnedNoValid: String { I18n.t("ai.the_plugin_returned_no_valid") }
    public static var aiThePromptFieldMustBe: String { I18n.t("ai.the_prompt_field_must_be") }
    public static var aiTranslationCacheCleared: String { I18n.t("ai.translation_cache_cleared") }
    public static var aiTranslationDeclined: String { I18n.t("ai.translation_declined") }
    public static var aiTranslationEngine: String { I18n.t("ai.translation_engine") }
    public static var aiTranslationParagraphCountMismatch: String { I18n.t("ai.translation_paragraph_count_mismatch") }
    public static var aiTranslationParagraphCountMismatchCheck: String { I18n.t("ai.translation_paragraph_count_mismatch_check") }
    public static var aiTranslationProgressDoesnTMatch: String { I18n.t("ai.translation_progress_doesn_t_match") }
    public static var aiTranslationPrompt: String { I18n.t("ai.translation_prompt") }
    public static var aiTranslationRulesDshPurge: String { I18n.t("ai.translation_rules_dsh_purge") }
    public static var aiUseCustomPrompts: String { I18n.t("ai.use_custom_prompts") }
    public static func aiUsing(_ arg0: String, _ arg1: String) -> String { I18n.f("ai.using", arg0, arg1) }
    public static var authAccountSignedOutOrSwitched: String { I18n.t("auth.account_signed_out_or_switched") }
    public static var authBrowserLogin: String { I18n.t("auth.browser_login") }
    public static var authBrowserLoginAndRefreshToken: String { I18n.t("auth.browser_login_and_refresh_token") }
    public static var authCouldNotSaveSignIn: String { I18n.t("auth.could_not_save_sign_in") }
    public static func authCouldNotSaveSignIn2(_ arg0: String) -> String { I18n.f("auth.could_not_save_sign_in_2", arg0) }
    public static func authCouldNotSaveSignIn2(_ arg0: Int) -> String { I18n.f("auth.could_not_save_sign_in_2", arg0) }
    public static func authCouldNotSaveSignIn2(_ arg0: Int64) -> String { I18n.f("auth.could_not_save_sign_in_2", arg0) }
    public static var authCouldnTOpenSignIn: String { I18n.t("auth.couldn_t_open_sign_in") }
    public static var authExchangingToken: String { I18n.t("auth.exchanging_token") }
    public static var authFailedToLoadLoginPage: String { I18n.t("auth.failed_to_load_login_page") }
    public static var authInvalidSignInUrl: String { I18n.t("auth.invalid_sign_in_url") }
    public static var authNoAuthorizationCodeInLogin: String { I18n.t("auth.no_authorization_code_in_login") }
    public static var authOpeningPixivSignInPage: String { I18n.t("auth.opening_pixiv_sign_in_page") }
    public static var authPleaseWait: String { I18n.t("auth.please_wait") }
    public static var authReloadLoginPage: String { I18n.t("auth.reload_login_page") }
    public static var authResponseIsMissingAccessToken: String { I18n.t("auth.response_is_missing_access_token") }
    public static var authResponseIsMissingRefreshToken: String { I18n.t("auth.response_is_missing_refresh_token") }
    public static var authSignInCanceled: String { I18n.t("auth.sign_in_canceled") }
    public static func authSignInFailedHttp(_ arg0: String, _ arg1: String) -> String { I18n.f("auth.sign_in_failed_http", arg0, arg1) }
    public static var authSignInFailedPleaseTry: String { I18n.t("auth.sign_in_failed_please_try") }
    public static var authSignInStateChangedPlease: String { I18n.t("auth.sign_in_state_changed_please") }
    public static var authSignInToPixiv: String { I18n.t("auth.sign_in_to_pixiv") }
    public static var authSignInWithRefreshToken: String { I18n.t("auth.sign_in_with_refresh_token") }
    public static var authSignedIn: String { I18n.t("auth.signed_in") }
    public static var authSignedOut: String { I18n.t("auth.signed_out") }
    public static var authSystemBrowserOpenedYouWill: String { I18n.t("auth.system_browser_opened_you_will") }
    public static var authUseBrowserLoginInstead: String { I18n.t("auth.use_browser_login_instead") }
    public static var authWebLoginStateWillBe: String { I18n.t("auth.web_login_state_will_be") }
    public static var bookmarkAdd: String { I18n.t("bookmark.add") }
    public static var bookmarkAllTags: String { I18n.t("bookmark.all_tags") }
    public static var bookmarkBookmarkChangeUnconfirmedReloadAnd: String { I18n.t("bookmark.bookmark_change_unconfirmed_reload_and") }
    public static var bookmarkBookmarkChangedOnAnotherDevice: String { I18n.t("bookmark.bookmark_changed_on_another_device") }
    public static var bookmarkBookmarkDetailsMissing: String { I18n.t("bookmark.bookmark_details_missing") }
    public static var bookmarkBookmarkRequestFailed: String { I18n.t("bookmark.bookmark_request_failed") }
    public static var bookmarkBookmarkStatusMissing: String { I18n.t("bookmark.bookmark_status_missing") }
    public static var bookmarkBookmarkTagListMissing: String { I18n.t("bookmark.bookmark_tag_list_missing") }
    public static var bookmarkBookmarkTagNameIsEmpty: String { I18n.t("bookmark.bookmark_tag_name_is_empty") }
    public static var bookmarkBookmarkTagStateMissing: String { I18n.t("bookmark.bookmark_tag_state_missing") }
    public static func bookmarkBookmarkTags(_ arg0: String) -> String { I18n.f("bookmark.bookmark_tags", arg0) }
    public static func bookmarkBookmarkTags(_ arg0: Int) -> String { I18n.f("bookmark.bookmark_tags", arg0) }
    public static func bookmarkBookmarkTags(_ arg0: Int64) -> String { I18n.f("bookmark.bookmark_tags", arg0) }
    public static var bookmarkBookmarkTagsMissing: String { I18n.t("bookmark.bookmark_tags_missing") }
    public static var bookmarkBookmarkedWorkMissingId: String { I18n.t("bookmark.bookmarked_work_missing_id") }
    public static var bookmarkBookmarkedWorksListMissing: String { I18n.t("bookmark.bookmarked_works_list_missing") }
    public static var bookmarkCheckingYourBookmarkAndTags: String { I18n.t("bookmark.checking_your_bookmark_and_tags") }
    public static var bookmarkCouldnTConfirmTheChange: String { I18n.t("bookmark.couldn_t_confirm_the_change") }
    public static var bookmarkCouldnTReadBookmarkDetails: String { I18n.t("bookmark.couldn_t_read_bookmark_details") }
    public static var bookmarkDelete: String { I18n.t("bookmark.delete") }
    public static var bookmarkDeleteFromPixiv: String { I18n.t("bookmark.delete_from_pixiv") }
    public static var bookmarkDeleteThisBookmarkAndIts: String { I18n.t("bookmark.delete_this_bookmark_and_its") }
    public static var bookmarkExistingTags: String { I18n.t("bookmark.existing_tags") }
    public static var bookmarkInvalidBookmarkPaginationCursor: String { I18n.t("bookmark.invalid_bookmark_pagination_cursor") }
    public static var bookmarkInvalidBookmarkRequestParameters: String { I18n.t("bookmark.invalid_bookmark_request_parameters") }
    public static var bookmarkInvalidBookmarkResponseFormat: String { I18n.t("bookmark.invalid_bookmark_response_format") }
    public static var bookmarkInvalidBookmarkTagData: String { I18n.t("bookmark.invalid_bookmark_tag_data") }
    public static var bookmarkInvalidBookmarkTagFormat: String { I18n.t("bookmark.invalid_bookmark_tag_format") }
    public static var bookmarkInvalidBookmarkVisibility: String { I18n.t("bookmark.invalid_bookmark_visibility") }
    public static var bookmarkInvalidBookmarkedWorksFormat: String { I18n.t("bookmark.invalid_bookmarked_works_format") }
    public static var bookmarkNoChangesToBookmark: String { I18n.t("bookmark.no_changes_to_bookmark") }
    public static var bookmarkNoTagsYetYouCan: String { I18n.t("bookmark.no_tags_yet_you_can") }
    public static var bookmarkOthersCanSeeThisBookmark: String { I18n.t("bookmark.others_can_see_this_bookmark") }
    public static var bookmarkPrivate: String { I18n.t("bookmark.private") }
    public static var bookmarkReload: String { I18n.t("bookmark.reload") }
    public static var bookmarkRemoveTagsContainingSpacesOr: String { I18n.t("bookmark.remove_tags_containing_spaces_or") }
    public static var bookmarkRetrySync: String { I18n.t("bookmark.retry_sync") }
    public static var bookmarkSaveAsPrivateBookmark: String { I18n.t("bookmark.save_as_private_bookmark") }
    public static var bookmarkSaveAsPublicBookmark: String { I18n.t("bookmark.save_as_public_bookmark") }
    public static var bookmarkSeparateBookmarkTagsWithSpaces: String { I18n.t("bookmark.separate_bookmark_tags_with_spaces") }
    public static var bookmarkSyncUnconfirmedHoldTheHeart: String { I18n.t("bookmark.sync_unconfirmed_hold_the_heart") }
    public static var bookmarkSyncing: String { I18n.t("bookmark.syncing") }
    public static var bookmarkUnbookmarkedStateDoesnTMatch: String { I18n.t("bookmark.unbookmarked_state_doesn_t_match") }
    public static var bookmarkUntagged: String { I18n.t("bookmark.untagged") }
    public static func collectionArtwork(_ arg0: String) -> String { I18n.f("collection.artwork", arg0) }
    public static func collectionArtwork(_ arg0: Int) -> String { I18n.f("collection.artwork", arg0) }
    public static func collectionArtwork(_ arg0: Int64) -> String { I18n.f("collection.artwork", arg0) }
    public static var collectionCollections: String { I18n.t("collection.collections") }
    public static var collectionCouldnTLoadThisCollection: String { I18n.t("collection.couldn_t_load_this_collection") }
    public static var collectionEndOfList: String { I18n.t("collection.end_of_list") }
    public static var collectionNoCollectionsYetPullTo: String { I18n.t("collection.no_collections_yet_pull_to") }
    public static var collectionOpenOnWeb: String { I18n.t("collection.open_on_web") }
    public static var commentAddComment: String { I18n.t("comment.add_comment") }
    public static var commentAllCommentsAreHere: String { I18n.t("comment.all_comments_are_here") }
    public static var commentAnonymousUser: String { I18n.t("comment.anonymous_user") }
    public static var commentCancelReply: String { I18n.t("comment.cancel_reply") }
    public static var commentCommentCannotBeEmpty: String { I18n.t("comment.comment_cannot_be_empty") }
    public static var commentCommentWasNotPostedIt: String { I18n.t("comment.comment_was_not_posted_it") }
    public static func commentComments(_ count: Int) -> String { I18n.f("comment.comments", count) }
    public static func commentComments(_ count: Int64) -> String { I18n.f("comment.comments", count) }
    public static func commentComments2(_ arg0: String) -> String { I18n.f("comment.comments_2", arg0) }
    public static func commentComments2(_ arg0: Int) -> String { I18n.f("comment.comments_2", arg0) }
    public static func commentComments2(_ arg0: Int64) -> String { I18n.f("comment.comments_2", arg0) }
    public static var commentComments3: String { I18n.t("comment.comments_3") }
    public static func commentCommentsCanBeAtMost(_ count: Int) -> String { I18n.f("comment.comments_can_be_at_most", count) }
    public static func commentCommentsCanBeAtMost(_ count: Int64) -> String { I18n.f("comment.comments_can_be_at_most", count) }
    public static var commentCommentsSentTooFastWait: String { I18n.t("comment.comments_sent_too_fast_wait") }
    public static var commentCouldNotReadStampsTry: String { I18n.t("comment.could_not_read_stamps_try") }
    public static var commentDeactivatedUser: String { I18n.t("comment.deactivated_user") }
    public static var commentDelete: String { I18n.t("comment.delete") }
    public static var commentDeleteThisComment: String { I18n.t("comment.delete_this_comment") }
    public static var commentDeletedItemsCannotBeRecovered: String { I18n.t("comment.deleted_items_cannot_be_recovered") }
    public static var commentDeleting: String { I18n.t("comment.deleting") }
    public static var commentFailedToLoadCommentsTry: String { I18n.t("comment.failed_to_load_comments_try") }
    public static var commentFailedToLoadRepliesTry: String { I18n.t("comment.failed_to_load_replies_try") }
    public static var commentGoToWebLogin: String { I18n.t("comment.go_to_web_login") }
    public static var commentHideComments: String { I18n.t("comment.hide_comments") }
    public static var commentHideReplies: String { I18n.t("comment.hide_replies") }
    public static var commentInvalidArtworkId: String { I18n.t("comment.invalid_artwork_id") }
    public static var commentInvalidCommentId: String { I18n.t("comment.invalid_comment_id") }
    public static var commentInvalidStamp: String { I18n.t("comment.invalid_stamp") }
    public static var commentLoadMoreComments: String { I18n.t("comment.load_more_comments") }
    public static var commentLoadMoreReplies: String { I18n.t("comment.load_more_replies") }
    public static var commentLoadingComments: String { I18n.t("comment.loading_comments") }
    public static var commentLoadingStamps: String { I18n.t("comment.loading_stamps") }
    public static var commentLogInToPostComments: String { I18n.t("comment.log_in_to_post_comments") }
    public static var commentNoCommentsYet: String { I18n.t("comment.no_comments_yet") }
    public static var commentNoCommentsYetWriteThe: String { I18n.t("comment.no_comments_yet_write_the") }
    public static var commentReply: String { I18n.t("comment.reply") }
    public static func commentReplyTo(_ arg0: String) -> String { I18n.f("comment.reply_to", arg0) }
    public static func commentReplyTo(_ arg0: Int) -> String { I18n.f("comment.reply_to", arg0) }
    public static func commentReplyTo(_ arg0: Int64) -> String { I18n.f("comment.reply_to", arg0) }
    public static func commentReplyTo2(_ arg0: String) -> String { I18n.f("comment.reply_to_2", arg0) }
    public static func commentReplyTo2(_ arg0: Int) -> String { I18n.f("comment.reply_to_2", arg0) }
    public static func commentReplyTo2(_ arg0: Int64) -> String { I18n.f("comment.reply_to_2", arg0) }
    public static var commentSend: String { I18n.t("comment.send") }
    public static var commentSending: String { I18n.t("comment.sending") }
    public static var commentStamps: String { I18n.t("comment.stamps") }
    public static var commentViewAllComments: String { I18n.t("comment.view_all_comments") }
    public static var commentViewReplies: String { I18n.t("comment.view_replies") }
    public static var commentWriteAComment: String { I18n.t("comment.write_a_comment") }
    public static var commonAccountChangedOrSignedOut: String { I18n.t("common.account_changed_or_signed_out") }
    public static var commonAddToLocalFavorites: String { I18n.t("common.add_to_local_favorites") }
    public static var commonAiTranslate: String { I18n.t("common.ai_translate") }
    public static var commonArtist: String { I18n.t("common.artist") }
    public static var commonBack: String { I18n.t("common.back") }
    public static var commonBackToLatestIssue: String { I18n.t("common.back_to_latest_issue") }
    public static func commonBatchDoneSucceededSkippedFailed(_ arg0: String, _ arg1: String, _ arg2: String) -> String { I18n.f("common.batch_done_succeeded_skipped_failed", arg0, arg1, arg2) }
    public static func commonBookmarks(_ count: Int) -> String { I18n.f("common.bookmarks", count) }
    public static func commonBookmarks(_ count: Int64) -> String { I18n.f("common.bookmarks", count) }
    public static var commonBookmarks2: String { I18n.t("common.bookmarks_2") }
    public static var commonBrowse: String { I18n.t("common.browse") }
    public static var commonCancel: String { I18n.t("common.cancel") }
    public static var commonCancelTranslation: String { I18n.t("common.cancel_translation") }
    public static func commonChars(_ count: Int) -> String { I18n.f("common.chars", count) }
    public static func commonChars(_ count: Int64) -> String { I18n.f("common.chars", count) }
    public static var commonCheckForUpdates: String { I18n.t("common.check_for_updates") }
    public static var commonChecking: String { I18n.t("common.checking") }
    public static var commonClear: String { I18n.t("common.clear") }
    public static var commonClose: String { I18n.t("common.close") }
    public static var commonCloudFollowingNeedsInApp: String { I18n.t("common.cloud_following_needs_in_app") }
    public static var commonCopyLink: String { I18n.t("common.copy_link") }
    public static var commonCouldNotPlaceTextShowing: String { I18n.t("common.could_not_place_text_showing") }
    public static var commonCouldnTDownloadOriginalImage: String { I18n.t("common.couldn_t_download_original_image") }
    public static var commonCouldnTLoadPleaseTry: String { I18n.t("common.couldn_t_load_please_try") }
    public static func commonCouldnTLoadRecommendationsHttp(_ arg0: String) -> String { I18n.f("common.couldn_t_load_recommendations_http", arg0) }
    public static func commonCouldnTLoadRecommendationsHttp(_ arg0: Int) -> String { I18n.f("common.couldn_t_load_recommendations_http", arg0) }
    public static func commonCouldnTLoadRecommendationsHttp(_ arg0: Int64) -> String { I18n.f("common.couldn_t_load_recommendations_http", arg0) }
    public static var commonCouldnTSave: String { I18n.t("common.couldn_t_save") }
    public static var commonCouldnTSaveProgressYou: String { I18n.t("common.couldn_t_save_progress_you") }
    public static var commonDaily: String { I18n.t("common.daily") }
    public static var commonDailyRanking: String { I18n.t("common.daily_ranking") }
    public static var commonDeselectAll: String { I18n.t("common.deselect_all") }
    public static func commonDownload(_ arg0: String) -> String { I18n.f("common.download", arg0) }
    public static func commonDownload(_ arg0: Int) -> String { I18n.f("common.download", arg0) }
    public static func commonDownload(_ arg0: Int64) -> String { I18n.f("common.download", arg0) }
    public static var commonDownload2: String { I18n.t("common.download_2") }
    public static var commonDownloadQueue: String { I18n.t("common.download_queue") }
    public static var commonEmptyResponse: String { I18n.t("common.empty_response") }
    public static var commonEnableTranslationAndSetUp: String { I18n.t("common.enable_translation_and_set_up") }
    public static var commonEnterAValidServiceUrl: String { I18n.t("common.enter_a_valid_service_url") }
    public static func commonFailedToDecodeUgoiraFrame(_ arg0: String) -> String { I18n.f("common.failed_to_decode_ugoira_frame", arg0) }
    public static func commonFailedToDecodeUgoiraFrame(_ arg0: Int) -> String { I18n.f("common.failed_to_decode_ugoira_frame", arg0) }
    public static func commonFailedToDecodeUgoiraFrame(_ arg0: Int64) -> String { I18n.f("common.failed_to_decode_ugoira_frame", arg0) }
    public static var commonFailedToLoadCloudFollowed: String { I18n.t("common.failed_to_load_cloud_followed") }
    public static var commonFailedToReadCloudFollowed: String { I18n.t("common.failed_to_read_cloud_followed") }
    public static var commonFeed: String { I18n.t("common.feed") }
    public static var commonFillGaps: String { I18n.t("common.fill_gaps") }
    public static var commonFollowSystem: String { I18n.t("common.follow_system") }
    public static var commonForMen: String { I18n.t("common.for_men") }
    public static var commonForWomen: String { I18n.t("common.for_women") }
    public static var commonForYou: String { I18n.t("common.for_you") }
    public static var commonGifEncodingFailed: String { I18n.t("common.gif_encoding_failed") }
    public static var commonHideThumbnails: String { I18n.t("common.hide_thumbnails") }
    public static var commonHorizontalPaging: String { I18n.t("common.horizontal_paging") }
    public static func commonHttpYouMayNeedTo(_ arg0: String) -> String { I18n.f("common.http_you_may_need_to", arg0) }
    public static func commonHttpYouMayNeedTo(_ arg0: Int) -> String { I18n.f("common.http_you_may_need_to", arg0) }
    public static func commonHttpYouMayNeedTo(_ arg0: Int64) -> String { I18n.f("common.http_you_may_need_to", arg0) }
    public static var commonICouldnTReadThe: String { I18n.t("common.i_couldn_t_read_the") }
    public static var commonIllustration: String { I18n.t("common.illustration") }
    public static var commonInvalidImageUrl: String { I18n.t("common.invalid_image_url") }
    public static var commonInvalidUrl: String { I18n.t("common.invalid_url") }
    public static var commonInvalidUrl2: String { I18n.t("common.invalid_url_2") }
    public static func commonLabel(_ arg0: String, _ arg1: String) -> String { I18n.f("common.label", arg0, arg1) }
    public static var commonLater: String { I18n.t("common.later") }
    public static var commonLatestIssue: String { I18n.t("common.latest_issue") }
    public static var commonLoadMore: String { I18n.t("common.load_more") }
    public static var commonLoading: String { I18n.t("common.loading") }
    public static var commonLoading2: String { I18n.t("common.loading_2") }
    public static var commonLoadingTranslation: String { I18n.t("common.loading_translation") }
    public static var commonLogInToPixivFirst: String { I18n.t("common.log_in_to_pixiv_first") }
    public static var commonManga: String { I18n.t("common.manga") }
    public static var commonMonthlyRanking: String { I18n.t("common.monthly_ranking") }
    public static var commonMuteArtist: String { I18n.t("common.mute_artist") }
    public static var commonNewVersionAvailable: String { I18n.t("common.new_version_available") }
    public static func commonNewVersionVAvailable(_ arg0: String) -> String { I18n.f("common.new_version_v_available", arg0) }
    public static func commonNewVersionVAvailable(_ arg0: Int) -> String { I18n.f("common.new_version_v_available", arg0) }
    public static func commonNewVersionVAvailable(_ arg0: Int64) -> String { I18n.f("common.new_version_v_available", arg0) }
    public static var commonNextDay: String { I18n.t("common.next_day") }
    public static var commonNoDialogueFound: String { I18n.t("common.no_dialogue_found") }
    public static var commonNoMangaRecommendationsYetCheck: String { I18n.t("common.no_manga_recommendations_yet_check") }
    public static var commonNoMoreRecommendations: String { I18n.t("common.no_more_recommendations") }
    public static var commonNoNovelRecommendationsYetCheck: String { I18n.t("common.no_novel_recommendations_yet_check") }
    public static var commonNoOriginalImageUrlAvailable: String { I18n.t("common.no_original_image_url_available") }
    public static var commonNoRecommendationsYetCheckBack: String { I18n.t("common.no_recommendations_yet_check_back") }
    public static var commonNotSetUp: String { I18n.t("common.not_set_up") }
    public static var commonNotSignedIn: String { I18n.t("common.not_signed_in") }
    public static var commonNovel: String { I18n.t("common.novel") }
    public static var commonOpenInBrowser: String { I18n.t("common.open_in_browser") }
    public static var commonOriginal: String { I18n.t("common.original") }
    public static var commonOriginal2: String { I18n.t("common.original_2") }
    public static var commonOriginal3: String { I18n.t("common.original_3") }
    public static func commonPage(_ arg0: String) -> String { I18n.f("common.page", arg0) }
    public static func commonPage(_ arg0: Int) -> String { I18n.f("common.page", arg0) }
    public static func commonPage(_ arg0: Int64) -> String { I18n.f("common.page", arg0) }
    public static var commonPending: String { I18n.t("common.pending") }
    public static var commonPreviousDay: String { I18n.t("common.previous_day") }
    public static var commonProfile: String { I18n.t("common.profile") }
    public static var commonPublic: String { I18n.t("common.public") }
    public static var commonR18OnlyRequiresIn: String { I18n.t("common.r_18_only_requires_in") }
    public static var commonR18OnlyRequiresLogin: String { I18n.t("common.r_18_only_requires_login") }
    public static var commonRanking: String { I18n.t("common.ranking") }
    public static var commonRefresh: String { I18n.t("common.refresh") }
    public static var commonRelatedRecommendationsReturnedEmpty: String { I18n.t("common.related_recommendations_returned_empty") }
    public static var commonRemoveFromLocalFavorites: String { I18n.t("common.remove_from_local_favorites") }
    public static var commonResponseIsNotJson: String { I18n.t("common.response_is_not_json") }
    public static var commonRetranslate: String { I18n.t("common.retranslate") }
    public static var commonRetry: String { I18n.t("common.retry") }
    public static var commonRetryFailedPreviousTranslationKept: String { I18n.t("common.retry_failed_previous_translation_kept") }
    public static var commonRetryThisPage: String { I18n.t("common.retry_this_page") }
    public static var commonRookie: String { I18n.t("common.rookie") }
    public static func commonSaveAllPages(_ count: Int) -> String { I18n.f("common.save_all_pages", count) }
    public static func commonSaveAllPages(_ count: Int64) -> String { I18n.f("common.save_all_pages", count) }
    public static func commonSaveCurrentPagePage(_ arg0: String) -> String { I18n.f("common.save_current_page_page", arg0) }
    public static func commonSaveCurrentPagePage(_ arg0: Int) -> String { I18n.f("common.save_current_page_page", arg0) }
    public static func commonSaveCurrentPagePage(_ arg0: Int64) -> String { I18n.f("common.save_current_page_page", arg0) }
    public static var commonSaved: String { I18n.t("common.saved") }
    public static func commonSavedOfToPhotos(_ arg0: String, _ arg1: String) -> String { I18n.f("common.saved_of_to_photos", arg0, arg1) }
    public static var commonSearch: String { I18n.t("common.search") }
    public static var commonSelectAll: String { I18n.t("common.select_all") }
    public static var commonSelectPagesToDownload: String { I18n.t("common.select_pages_to_download") }
    public static func commonSelected(_ arg0: String) -> String { I18n.f("common.selected", arg0) }
    public static func commonSelected(_ arg0: Int) -> String { I18n.f("common.selected", arg0) }
    public static func commonSelected(_ arg0: Int64) -> String { I18n.f("common.selected", arg0) }
    public static func commonSeries(_ arg0: String) -> String { I18n.f("common.series", arg0) }
    public static func commonSeries(_ arg0: Int) -> String { I18n.f("common.series", arg0) }
    public static func commonSeries(_ arg0: Int64) -> String { I18n.f("common.series", arg0) }
    public static var commonSeries2: String { I18n.t("common.series_2") }
    public static func commonSeriesChapter(_ arg0: String, _ arg1: String) -> String { I18n.f("common.series_chapter", arg0, arg1) }
    public static var commonSetUp: String { I18n.t("common.set_up") }
    public static var commonSettings: String { I18n.t("common.settings") }
    public static var commonShare: String { I18n.t("common.share") }
    public static var commonShowThumbnails: String { I18n.t("common.show_thumbnails") }
    public static var commonSignIn: String { I18n.t("common.sign_in") }
    public static var commonSignIn2: String { I18n.t("common.sign_in_2") }
    public static var commonSignInExpiredPleaseSign: String { I18n.t("common.sign_in_expired_please_sign") }
    public static var commonSignInToPixivFirst: String { I18n.t("common.sign_in_to_pixiv_first") }
    public static var commonSignInToSeeYour: String { I18n.t("common.sign_in_to_see_your") }
    public static var commonSignInToViewR: String { I18n.t("common.sign_in_to_view_r") }
    public static var commonSomeTextLeftUnchanged: String { I18n.t("common.some_text_left_unchanged") }
    public static var commonSwitchEngine: String { I18n.t("common.switch_engine") }
    public static var commonSwitchToHorizontalPaging: String { I18n.t("common.switch_to_horizontal_paging") }
    public static var commonSwitchToVerticalScrolling: String { I18n.t("common.switch_to_vertical_scrolling") }
    public static var commonTranslate: String { I18n.t("common.translate") }
    public static var commonTranslateAllPages: String { I18n.t("common.translate_all_pages") }
    public static var commonTranslateThisPage: String { I18n.t("common.translate_this_page") }
    public static var commonTranslating: String { I18n.t("common.translating") }
    public static var commonTranslation: String { I18n.t("common.translation") }
    public static var commonTranslationStoppedCheckTheCurrent: String { I18n.t("common.translation_stopped_check_the_current") }
    public static var commonTypeset: String { I18n.t("common.typeset") }
    public static var commonUgoira: String { I18n.t("common.ugoira") }
    public static var commonUnexpectedCloudFollowedSeriesResponse: String { I18n.t("common.unexpected_cloud_followed_series_response") }
    public static var commonUnexpectedResponseFormat: String { I18n.t("common.unexpected_response_format") }
    public static var commonUnmute: String { I18n.t("common.unmute") }
    public static var commonUpdateAvailable: String { I18n.t("common.update_available") }
    public static func commonUserSearchFailedHttp(_ arg0: String) -> String { I18n.f("common.user_search_failed_http", arg0) }
    public static func commonUserSearchFailedHttp(_ arg0: Int) -> String { I18n.f("common.user_search_failed_http", arg0) }
    public static func commonUserSearchFailedHttp(_ arg0: Int64) -> String { I18n.f("common.user_search_failed_http", arg0) }
    public static var commonVerticalScroll: String { I18n.t("common.vertical_scroll") }
    public static func commonViews(_ count: Int) -> String { I18n.f("common.views", count) }
    public static func commonViews(_ count: Int64) -> String { I18n.f("common.views", count) }
    public static var commonWebLoginExpiredSignIn: String { I18n.t("common.web_login_expired_sign_in") }
    public static var commonWeekly: String { I18n.t("common.weekly") }
    public static var commonWeeklyRanking: String { I18n.t("common.weekly_ranking") }
    public static var commonWorking: String { I18n.t("common.working") }
    public static func detailAddedToDownloadQueuePages(_ count: Int) -> String { I18n.f("detail.added_to_download_queue_pages", count) }
    public static func detailAddedToDownloadQueuePages(_ count: Int64) -> String { I18n.f("detail.added_to_download_queue_pages", count) }
    public static func detailAddedToDownloadQueuePages2(_ count: Int) -> String { I18n.f("detail.added_to_download_queue_pages_2", count) }
    public static func detailAddedToDownloadQueuePages2(_ count: Int64) -> String { I18n.f("detail.added_to_download_queue_pages_2", count) }
    public static var detailAiGenerated: String { I18n.t("detail.ai_generated") }
    public static var detailAll: String { I18n.t("detail.all") }
    public static func detailArtist(_ arg0: String) -> String { I18n.f("detail.artist", arg0) }
    public static func detailArtist(_ arg0: Int) -> String { I18n.f("detail.artist", arg0) }
    public static func detailArtist(_ arg0: Int64) -> String { I18n.f("detail.artist", arg0) }
    public static var detailArtwork: String { I18n.t("detail.artwork") }
    public static var detailBackToTop: String { I18n.t("detail.back_to_top") }
    public static var detailBookmarkTags: String { I18n.t("detail.bookmark_tags") }
    public static var detailChaptersAndTracking: String { I18n.t("detail.chapters_and_tracking") }
    public static var detailCopiedToClipboard: String { I18n.t("detail.copied_to_clipboard") }
    public static var detailCouldNotLoadMoreRelated: String { I18n.t("detail.could_not_load_more_related") }
    public static var detailCouldnTLoadTryAgain: String { I18n.t("detail.couldn_t_load_try_again") }
    public static func detailCouldnTSave(_ arg0: String) -> String { I18n.f("detail.couldn_t_save", arg0) }
    public static func detailCouldnTSave(_ arg0: Int) -> String { I18n.f("detail.couldn_t_save", arg0) }
    public static func detailCouldnTSave(_ arg0: Int64) -> String { I18n.f("detail.couldn_t_save", arg0) }
    public static var detailDownload: String { I18n.t("detail.download") }
    public static func detailDownloadAllPages(_ count: Int) -> String { I18n.f("detail.download_all_pages", count) }
    public static func detailDownloadAllPages(_ count: Int64) -> String { I18n.f("detail.download_all_pages", count) }
    public static func detailDownloadCurrentPage(_ arg0: String, _ arg1: String) -> String { I18n.f("detail.download_current_page", arg0, arg1) }
    public static var detailDownloadHistoryErrorRetryFrom: String { I18n.t("detail.download_history_error_retry_from") }
    public static var detailDownloadOriginal: String { I18n.t("detail.download_original") }
    public static var detailDownloadToApp: String { I18n.t("detail.download_to_app") }
    public static var detailGeneratingAnimatedGif: String { I18n.t("detail.generating_animated_gif") }
    public static var detailGeneratingGif: String { I18n.t("detail.generating_gif") }
    public static var detailLikes: String { I18n.t("detail.likes") }
    public static var detailMangaTranslation: String { I18n.t("detail.manga_translation") }
    public static var detailMoreFromThisArtist: String { I18n.t("detail.more_from_this_artist") }
    public static func detailMuteTag(_ arg0: String) -> String { I18n.f("detail.mute_tag", arg0) }
    public static func detailMuteTag(_ arg0: Int) -> String { I18n.f("detail.mute_tag", arg0) }
    public static func detailMuteTag(_ arg0: Int64) -> String { I18n.f("detail.mute_tag", arg0) }
    public static var detailMuteThisArtwork: String { I18n.t("detail.mute_this_artwork") }
    public static func detailMuted(_ arg0: String) -> String { I18n.f("detail.muted", arg0) }
    public static func detailMuted(_ arg0: Int) -> String { I18n.f("detail.muted", arg0) }
    public static func detailMuted(_ arg0: Int64) -> String { I18n.f("detail.muted", arg0) }
    public static var detailNextChapter: String { I18n.t("detail.next_chapter") }
    public static func detailPid(_ arg0: String) -> String { I18n.f("detail.pid", arg0) }
    public static func detailPid(_ arg0: Int) -> String { I18n.f("detail.pid", arg0) }
    public static func detailPid(_ arg0: Int64) -> String { I18n.f("detail.pid", arg0) }
    public static var detailPreviousChapter: String { I18n.t("detail.previous_chapter") }
    public static var detailRelatedRecommendationsFailedToLoad: String { I18n.t("detail.related_recommendations_failed_to_load") }
    public static var detailRelatedWorks: String { I18n.t("detail.related_works") }
    public static func detailSaveAllPages(_ count: Int) -> String { I18n.f("detail.save_all_pages", count) }
    public static func detailSaveAllPages(_ count: Int64) -> String { I18n.f("detail.save_all_pages", count) }
    public static var detailSaveAnimatedGif: String { I18n.t("detail.save_animated_gif") }
    public static var detailSaveCover: String { I18n.t("detail.save_cover") }
    public static var detailSaveOriginalToPhotos: String { I18n.t("detail.save_original_to_photos") }
    public static func detailSaveThisPage(_ arg0: String, _ arg1: String) -> String { I18n.f("detail.save_this_page", arg0, arg1) }
    public static var detailSavedAnimatedGifToGallery: String { I18n.t("detail.saved_animated_gif_to_gallery") }
    public static func detailSavedOfOriginalsTheRest(_ arg0: String, _ arg1: String) -> String { I18n.f("detail.saved_of_originals_the_rest", arg0, arg1) }
    public static func detailSavedOriginalsToPhotos(_ count: Int) -> String { I18n.f("detail.saved_originals_to_photos", count) }
    public static func detailSavedOriginalsToPhotos(_ count: Int64) -> String { I18n.f("detail.saved_originals_to_photos", count) }
    public static func detailSavedPageToPhotos(_ arg0: String) -> String { I18n.f("detail.saved_page_to_photos", arg0) }
    public static func detailSavedPageToPhotos(_ arg0: Int) -> String { I18n.f("detail.saved_page_to_photos", arg0) }
    public static func detailSavedPageToPhotos(_ arg0: Int64) -> String { I18n.f("detail.saved_page_to_photos", arg0) }
    public static func detailSaving(_ arg0: String, _ arg1: String) -> String { I18n.f("detail.saving", arg0, arg1) }
    public static var detailSaving2: String { I18n.t("detail.saving_2") }
    public static var detailSelectedPagesAreAlreadyIn: String { I18n.t("detail.selected_pages_are_already_in") }
    public static func detailStartReadingPages(_ count: Int) -> String { I18n.f("detail.start_reading_pages", count) }
    public static func detailStartReadingPages(_ count: Int64) -> String { I18n.f("detail.start_reading_pages", count) }
    public static var detailThisChapterIsFilteredOr: String { I18n.t("detail.this_chapter_is_filtered_or") }
    public static var detailThisWorkIsMuted: String { I18n.t("detail.this_work_is_muted") }
    public static var detailUgoiraCanBeSavedAs: String { I18n.t("detail.ugoira_can_be_saved_as") }
    public static func detailUid(_ arg0: String) -> String { I18n.f("detail.uid", arg0) }
    public static func detailUid(_ arg0: Int) -> String { I18n.f("detail.uid", arg0) }
    public static func detailUid(_ arg0: Int64) -> String { I18n.f("detail.uid", arg0) }
    public static var detailViewCover: String { I18n.t("detail.view_cover") }
    public static var detailViewFullImage: String { I18n.t("detail.view_full_image") }
    public static var downloadCancelDownload: String { I18n.t("download.cancel_download") }
    public static var downloadClearCompleted: String { I18n.t("download.clear_completed") }
    public static var downloadConnectionTimedOut: String { I18n.t("download.connection_timed_out") }
    public static var downloadCouldnTConnectToThe: String { I18n.t("download.couldn_t_connect_to_the") }
    public static var downloadCouldnTReadDownloadHistory: String { I18n.t("download.couldn_t_read_download_history") }
    public static var downloadCouldnTSaveDownloadHistory: String { I18n.t("download.couldn_t_save_download_history") }
    public static func downloadCouldnTSaveImageHttp(_ arg0: String) -> String { I18n.f("download.couldn_t_save_image_http", arg0) }
    public static func downloadCouldnTSaveImageHttp(_ arg0: Int) -> String { I18n.f("download.couldn_t_save_image_http", arg0) }
    public static func downloadCouldnTSaveImageHttp(_ arg0: Int64) -> String { I18n.f("download.couldn_t_save_image_http", arg0) }
    public static var downloadCouldnTSaveTheImage: String { I18n.t("download.couldn_t_save_the_image") }
    public static var downloadDownloadComplete: String { I18n.t("download.download_complete") }
    public static var downloadDownloadFailed: String { I18n.t("download.download_failed") }
    public static func downloadDownloadFailed2(_ arg0: String) -> String { I18n.f("download.download_failed_2", arg0) }
    public static func downloadDownloadFailed2(_ arg0: Int) -> String { I18n.f("download.download_failed_2", arg0) }
    public static func downloadDownloadFailed2(_ arg0: Int64) -> String { I18n.f("download.download_failed_2", arg0) }
    public static var downloadDownloadHistoryIsMissingIts: String { I18n.t("download.download_history_is_missing_its") }
    public static var downloadDownloadPartiallyCompleted: String { I18n.t("download.download_partially_completed") }
    public static var downloadDownloading: String { I18n.t("download.downloading") }
    public static var downloadFilesAreStoredInFiles: String { I18n.t("download.files_are_stored_in_files") }
    public static var downloadInvalidDownloadFailureReason: String { I18n.t("download.invalid_download_failure_reason") }
    public static var downloadInvalidDownloadHistoryEntry: String { I18n.t("download.invalid_download_history_entry") }
    public static var downloadInvalidDownloadHistoryFormat: String { I18n.t("download.invalid_download_history_format") }
    public static var downloadInvalidDownloadHistoryState: String { I18n.t("download.invalid_download_history_state") }
    public static var downloadInvalidTemporaryDownloadFlag: String { I18n.t("download.invalid_temporary_download_flag") }
    public static var downloadNetworkError: String { I18n.t("download.network_error") }
    public static var downloadNoPermissionToAddTo: String { I18n.t("download.no_permission_to_add_to") }
    public static func downloadPagesFailed(_ count: Int, _ arg1: String) -> String { I18n.f("download.pages_failed", String(count), arg1) }
    public static var downloadPauseDownloads: String { I18n.t("download.pause_downloads") }
    public static var downloadPaused: String { I18n.t("download.paused") }
    public static var downloadPleaseTryAgain: String { I18n.t("download.please_try_again") }
    public static var downloadRemove: String { I18n.t("download.remove") }
    public static var downloadRemoveRecord: String { I18n.t("download.remove_record") }
    public static var downloadResumeDownloads: String { I18n.t("download.resume_downloads") }
    public static var downloadRetryFailed: String { I18n.t("download.retry_failed") }
    public static var downloadSaved: String { I18n.t("download.saved") }
    public static func downloadSavedPagesFailed(_ count: Int, _ arg1: String) -> String { I18n.f("download.saved_pages_failed", String(count), arg1) }
    public static func downloadSavedPagesToNexiopixiv(_ count: Int) -> String { I18n.f("download.saved_pages_to_nexiopixiv", count) }
    public static func downloadSavedPagesToNexiopixiv(_ count: Int64) -> String { I18n.f("download.saved_pages_to_nexiopixiv", count) }
    public static var downloadTransferInterruptedCheckYourConnection: String { I18n.t("download.transfer_interrupted_check_your_connection") }
    public static var downloadUnsupportedDownloadHistoryVersion: String { I18n.t("download.unsupported_download_history_version") }
    public static var downloadWaiting: String { I18n.t("download.waiting") }
    public static func downloadWaitingSavedFailed(_ arg0: String, _ arg1: String, _ arg2: String) -> String { I18n.f("download.waiting_saved_failed", arg0, arg1, arg2) }
    public static var downloadYourDownloadQueueIsEmpty: String { I18n.t("download.your_download_queue_is_empty") }
    public static var errorCanTConnectCheckYour: String { I18n.t("error.can_t_connect_check_your") }
    public static var errorCanTConnectIsYour: String { I18n.t("error.can_t_connect_is_your") }
    public static var errorConnectionTimedOutTryAnother: String { I18n.t("error.connection_timed_out_try_another") }
    public static var errorCouldnTResolveThePixiv: String { I18n.t("error.couldn_t_resolve_the_pixiv") }
    public static var errorHandshakeFailedTryAnotherProxy: String { I18n.t("error.handshake_failed_try_another_proxy") }
    public static var errorNetworkErrorCheckYourProxy: String { I18n.t("error.network_error_check_your_proxy") }
    public static var errorPageNotFoundHttp404: String { I18n.t("error.page_not_found_http_404") }
    public static func errorPixivBlockedTheRequestHttp(_ arg0: String) -> String { I18n.f("error.pixiv_blocked_the_request_http", arg0) }
    public static func errorPixivBlockedTheRequestHttp(_ arg0: Int) -> String { I18n.f("error.pixiv_blocked_the_request_http", arg0) }
    public static func errorPixivBlockedTheRequestHttp(_ arg0: Int64) -> String { I18n.f("error.pixiv_blocked_the_request_http", arg0) }
    public static func errorPixivSneezedHttpTryAgain(_ arg0: String) -> String { I18n.f("error.pixiv_sneezed_http_try_again", arg0) }
    public static func errorPixivSneezedHttpTryAgain(_ arg0: Int) -> String { I18n.f("error.pixiv_sneezed_http_try_again", arg0) }
    public static func errorPixivSneezedHttpTryAgain(_ arg0: Int64) -> String { I18n.f("error.pixiv_sneezed_http_try_again", arg0) }
    public static var errorSomethingWentWrongTryAgain: String { I18n.t("error.something_went_wrong_try_again") }
    public static func errorThatDidnTWorkHttp(_ arg0: String) -> String { I18n.f("error.that_didn_t_work_http", arg0) }
    public static func errorThatDidnTWorkHttp(_ arg0: Int) -> String { I18n.f("error.that_didn_t_work_http", arg0) }
    public static func errorThatDidnTWorkHttp(_ arg0: Int64) -> String { I18n.f("error.that_didn_t_work_http", arg0) }
    public static var errorTooManyRequestsHttp429: String { I18n.t("error.too_many_requests_http_429") }
    public static var fanboxAfterLoggingInToPixiv: String { I18n.t("fanbox.after_logging_in_to_pixiv") }
    public static var fanboxAfterLoggingInToPixiv2: String { I18n.t("fanbox.after_logging_in_to_pixiv_2") }
    public static var fanboxAudioWorks: String { I18n.t("fanbox.audio_works") }
    public static var fanboxCannotConnectToFanboxIs: String { I18n.t("fanbox.cannot_connect_to_fanbox_is") }
    public static var fanboxCannotFindFanboxAddressCheck: String { I18n.t("fanbox.cannot_find_fanbox_address_check") }
    public static var fanboxCouldNotParseFanboxCreator: String { I18n.t("fanbox.could_not_parse_fanbox_creator") }
    public static var fanboxCouldNotParseFanboxPost: String { I18n.t("fanbox.could_not_parse_fanbox_post") }
    public static var fanboxCouldNotParseFanboxPost2: String { I18n.t("fanbox.could_not_parse_fanbox_post_2") }
    public static var fanboxCreators: String { I18n.t("fanbox.creators") }
    public static var fanboxCreatorsIFollow: String { I18n.t("fanbox.creators_i_follow") }
    public static func fanboxFanboxApiFailedHttpTry(_ arg0: String) -> String { I18n.f("fanbox.fanbox_api_failed_http_try", arg0) }
    public static func fanboxFanboxApiFailedHttpTry(_ arg0: Int) -> String { I18n.f("fanbox.fanbox_api_failed_http_try", arg0) }
    public static func fanboxFanboxApiFailedHttpTry(_ arg0: Int64) -> String { I18n.f("fanbox.fanbox_api_failed_http_try", arg0) }
    public static var fanboxFanboxBlockedThisRequestHttp: String { I18n.t("fanbox.fanbox_blocked_this_request_http") }
    public static var fanboxFanboxCouldNotFindThis: String { I18n.t("fanbox.fanbox_could_not_find_this") }
    public static var fanboxFanboxCouldNotFindThis2: String { I18n.t("fanbox.fanbox_could_not_find_this_2") }
    public static var fanboxFanboxCreatorNotFound: String { I18n.t("fanbox.fanbox_creator_not_found") }
    public static var fanboxFanboxPosts: String { I18n.t("fanbox.fanbox_posts") }
    public static var fanboxFanboxRateLimitedRequestsHttp: String { I18n.t("fanbox.fanbox_rate_limited_requests_http") }
    public static func fanboxFanboxSneezedHttpTryAgain(_ arg0: String) -> String { I18n.f("fanbox.fanbox_sneezed_http_try_again", arg0) }
    public static func fanboxFanboxSneezedHttpTryAgain(_ arg0: Int) -> String { I18n.f("fanbox.fanbox_sneezed_http_try_again", arg0) }
    public static func fanboxFanboxSneezedHttpTryAgain(_ arg0: Int64) -> String { I18n.f("fanbox.fanbox_sneezed_http_try_again", arg0) }
    public static var fanboxFollowedCreatorsHaveNotPosted: String { I18n.t("fanbox.followed_creators_have_not_posted") }
    public static func fanboxFoundPostsTaggedAcrossAll(_ count: Int, _ arg1: String) -> String { I18n.f("fanbox.found_posts_tagged_across_all", String(count), arg1) }
    public static var fanboxFree: String { I18n.t("fanbox.free") }
    public static var fanboxGames: String { I18n.t("fanbox.games") }
    public static var fanboxImageNotFound: String { I18n.t("fanbox.image_not_found") }
    public static var fanboxJoinSubscribe: String { I18n.t("fanbox.join_subscribe") }
    public static var fanboxJoinToView: String { I18n.t("fanbox.join_to_view") }
    public static var fanboxLatestNewsFromFanbox: String { I18n.t("fanbox.latest_news_from_fanbox") }
    public static var fanboxLatestPostsFromFollowedCreators: String { I18n.t("fanbox.latest_posts_from_followed_creators") }
    public static var fanboxMembersOnly: String { I18n.t("fanbox.members_only") }
    public static var fanboxMerchHandmade: String { I18n.t("fanbox.merch_handmade") }
    public static var fanboxMonth: String { I18n.t("fanbox.month") }
    public static var fanboxMoviesAnime: String { I18n.t("fanbox.movies_anime") }
    public static var fanboxMusic: String { I18n.t("fanbox.music") }
    public static var fanboxNewest: String { I18n.t("fanbox.newest") }
    public static var fanboxNext: String { I18n.t("fanbox.next") }
    public static var fanboxNoMatchingCreatorsOrTags: String { I18n.t("fanbox.no_matching_creators_or_tags") }
    public static var fanboxNoMoreCreators: String { I18n.t("fanbox.no_more_creators") }
    public static var fanboxNoMorePosts: String { I18n.t("fanbox.no_more_posts") }
    public static var fanboxNoPostsUnderThisTag: String { I18n.t("fanbox.no_posts_under_this_tag") }
    public static var fanboxNoPostsYet: String { I18n.t("fanbox.no_posts_yet") }
    public static var fanboxNoneOfTheCreatorsYou: String { I18n.t("fanbox.none_of_the_creators_you") }
    public static var fanboxOldest: String { I18n.t("fanbox.oldest") }
    public static var fanboxOpen: String { I18n.t("fanbox.open") }
    public static var fanboxOther: String { I18n.t("fanbox.other") }
    public static var fanboxPaintingPhotographyArt: String { I18n.t("fanbox.painting_photography_art") }
    public static var fanboxPinned: String { I18n.t("fanbox.pinned") }
    public static func fanboxPlan(_ arg0: String) -> String { I18n.f("fanbox.plan", arg0) }
    public static func fanboxPlan(_ arg0: Int) -> String { I18n.f("fanbox.plan", arg0) }
    public static func fanboxPlan(_ arg0: Int64) -> String { I18n.f("fanbox.plan", arg0) }
    public static var fanboxPlans: String { I18n.t("fanbox.plans") }
    public static var fanboxPosts: String { I18n.t("fanbox.posts") }
    public static var fanboxPrevious: String { I18n.t("fanbox.previous") }
    public static var fanboxQuotedPost: String { I18n.t("fanbox.quoted_post") }
    public static var fanboxRecommendedCreators: String { I18n.t("fanbox.recommended_creators") }
    public static var fanboxRecommendedTags: String { I18n.t("fanbox.recommended_tags") }
    public static var fanboxSearchCreatorsAndTags: String { I18n.t("fanbox.search_creators_and_tags") }
    public static var fanboxSearchCreatorsOrTagsE: String { I18n.t("fanbox.search_creators_or_tags_e") }
    public static var fanboxSearchFanbox: String { I18n.t("fanbox.search_fanbox") }
    public static var fanboxSearchFanboxCreatorsAndTags: String { I18n.t("fanbox.search_fanbox_creators_and_tags") }
    public static var fanboxSoftwareHardware: String { I18n.t("fanbox.software_hardware") }
    public static var fanboxTags: String { I18n.t("fanbox.tags") }
    public static var fanboxThisCreatorSPageIs: String { I18n.t("fanbox.this_creator_s_page_is") }
    public static var fanboxThisPostHasNoDisplayable: String { I18n.t("fanbox.this_post_has_no_displayable") }
    public static var fanboxThisPostIsMembersOnly: String { I18n.t("fanbox.this_post_is_members_only") }
    public static var fanboxTranslating: String { I18n.t("fanbox.translating") }
    public static var fanboxTranslationFailedTryAgainLater: String { I18n.t("fanbox.translation_failed_try_again_later") }
    public static var fanboxUntitled: String { I18n.t("fanbox.untitled") }
    public static var fanboxViewAll: String { I18n.t("fanbox.view_all") }
    public static var fanboxViewMore: String { I18n.t("fanbox.view_more") }
    public static var fanboxViewProfile: String { I18n.t("fanbox.view_profile") }
    public static var fanboxVoiceActorSinger: String { I18n.t("fanbox.voice_actor_singer") }
    public static var fanboxVtuber: String { I18n.t("fanbox.vtuber") }
    public static var fanboxYoutuberStreamer: String { I18n.t("fanbox.youtuber_streamer") }
    public static var favoriteABookmarkSyncIsIn: String { I18n.t("favorite.a_bookmark_sync_is_in") }
    public static var favoriteBookmarkEditingClosed: String { I18n.t("favorite.bookmark_editing_closed") }
    public static var favoriteBookmarkStatusChangedTryAgain: String { I18n.t("favorite.bookmark_status_changed_try_again") }
    public static var favoriteCloseBookmarkEditingFirst: String { I18n.t("favorite.close_bookmark_editing_first") }
    public static var favoriteDuplicateBookmarkPaginationCursor: String { I18n.t("favorite.duplicate_bookmark_pagination_cursor") }
    public static var favoriteFailedToSaveFavoritesData: String { I18n.t("favorite.failed_to_save_favorites_data") }
    public static var favoriteLike: String { I18n.t("favorite.like") }
    public static var favoriteLocal: String { I18n.t("favorite.local") }
    public static func favoriteLocalFavoritesFailedToSync(_ count: Int) -> String { I18n.f("favorite.local_favorites_failed_to_sync", count) }
    public static func favoriteLocalFavoritesFailedToSync(_ count: Int64) -> String { I18n.f("favorite.local_favorites_failed_to_sync", count) }
    public static var favoriteLogInToViewNovel: String { I18n.t("favorite.log_in_to_view_novel") }
    public static var favoriteNoLikedNovelsYetTap: String { I18n.t("favorite.no_liked_novels_yet_tap") }
    public static var favoriteNoMatchingBookmarksTryA: String { I18n.t("favorite.no_matching_bookmarks_try_a") }
    public static var favoriteNoMatchingPrivateBookmarksTry: String { I18n.t("favorite.no_matching_private_bookmarks_try") }
    public static var favoriteNoMatchingPrivateNovelBookmarks: String { I18n.t("favorite.no_matching_private_novel_bookmarks") }
    public static var favoriteNoMatchingPublicNovelBookmarks: String { I18n.t("favorite.no_matching_public_novel_bookmarks") }
    public static var favoriteNoSavedWorksYetTap: String { I18n.t("favorite.no_saved_works_yet_tap") }
    public static var favoriteRemoveFromFavorites: String { I18n.t("favorite.remove_from_favorites") }
    public static var favoriteRemovedFromFavorites: String { I18n.t("favorite.removed_from_favorites") }
    public static var favoriteSavedLocallyAndPrivatelyOn: String { I18n.t("favorite.saved_locally_and_privately_on") }
    public static var favoriteSavedLocallyPixivSyncUnconfirmed: String { I18n.t("favorite.saved_locally_pixiv_sync_unconfirmed") }
    public static var favoriteSavedLocallyYourExistingBookmark: String { I18n.t("favorite.saved_locally_your_existing_bookmark") }
    public static var favoriteSignInThenHoldThe: String { I18n.t("favorite.sign_in_then_hold_the") }
    public static var favoriteSignInToTagYour: String { I18n.t("favorite.sign_in_to_tag_your") }
    public static var favoriteSomeFavoritesDataCouldNot: String { I18n.t("favorite.some_favorites_data_could_not") }
    public static func favoriteSyncedLocalFavoritesToPixiv(_ arg0: String) -> String { I18n.f("favorite.synced_local_favorites_to_pixiv", arg0) }
    public static func favoriteSyncedLocalFavoritesToPixiv(_ arg0: Int) -> String { I18n.f("favorite.synced_local_favorites_to_pixiv", arg0) }
    public static func favoriteSyncedLocalFavoritesToPixiv(_ arg0: Int64) -> String { I18n.f("favorite.synced_local_favorites_to_pixiv", arg0) }
    public static var favoriteSyncingBookmarks: String { I18n.t("favorite.syncing_bookmarks") }
    public static var favoriteTheseNovelsAreHiddenBy: String { I18n.t("favorite.these_novels_are_hidden_by") }
    public static var favoriteTheseWorksAreHiddenBy: String { I18n.t("favorite.these_works_are_hidden_by") }
    public static var favoriteThisWorkIsSyncing: String { I18n.t("favorite.this_work_is_syncing") }
    public static var favoriteUnlike: String { I18n.t("favorite.unlike") }
    public static var feedAllCaughtUp: String { I18n.t("feed.all_caught_up") }
    public static func feedColumns(_ count: Int) -> String { I18n.f("feed.columns", count) }
    public static func feedColumns(_ count: Int64) -> String { I18n.f("feed.columns", count) }
    public static var feedCouldnTLoadFeed: String { I18n.t("feed.couldn_t_load_feed") }
    public static var feedFeedColumns: String { I18n.t("feed.feed_columns") }
    public static var feedFeedSettings: String { I18n.t("feed.feed_settings") }
    public static var feedFeedTabs: String { I18n.t("feed.feed_tabs") }
    public static var feedFollowList: String { I18n.t("feed.follow_list") }
    public static var feedFollowing: String { I18n.t("feed.following") }
    public static var feedIllustManga: String { I18n.t("feed.illust_manga") }
    public static var feedLatestChapterRead: String { I18n.t("feed.latest_chapter_read") }
    public static var feedLatestChapterUnread: String { I18n.t("feed.latest_chapter_unread") }
    public static var feedLoadingPixivCloudFollowedSeries: String { I18n.t("feed.loading_pixiv_cloud_followed_series") }
    public static var feedMypixiv: String { I18n.t("feed.mypixiv") }
    public static var feedMypixivFriendsHavenTPosted: String { I18n.t("feed.mypixiv_friends_haven_t_posted") }
    public static var feedNoFollowedNovelSeriesIn: String { I18n.t("feed.no_followed_novel_series_in") }
    public static var feedNoLatestWorksYet: String { I18n.t("feed.no_latest_works_yet") }
    public static var feedNoNewWorksYetCheck: String { I18n.t("feed.no_new_works_yet_check") }
    public static var feedNoNovelsYet: String { I18n.t("feed.no_novels_yet") }
    public static var feedNothingHereYet: String { I18n.t("feed.nothing_here_yet") }
    public static var feedNovelCloudFollowing: String { I18n.t("feed.novel_cloud_following") }
    public static var feedNovelSeries: String { I18n.t("feed.novel_series") }
    public static var feedPixivCloudFollowedSeries: String { I18n.t("feed.pixiv_cloud_followed_series") }
    public static func feedPixivCloudFollowedSeries2(_ arg0: String) -> String { I18n.f("feed.pixiv_cloud_followed_series_2", arg0) }
    public static func feedPixivCloudFollowedSeries2(_ arg0: Int) -> String { I18n.f("feed.pixiv_cloud_followed_series_2", arg0) }
    public static func feedPixivCloudFollowedSeries2(_ arg0: Int64) -> String { I18n.f("feed.pixiv_cloud_followed_series_2", arg0) }
    public static var feedScrollUpForMore: String { I18n.t("feed.scroll_up_for_more") }
    public static var feedSignInToSeeNew: String { I18n.t("feed.sign_in_to_see_new") }
    public static var feedSingleColumn: String { I18n.t("feed.single_column") }
    public static func feedUnread(_ arg0: String, _ arg1: String) -> String { I18n.f("feed.unread", arg0, arg1) }
    public static var feedYouReAllCaughtUp: String { I18n.t("feed.you_re_all_caught_up") }
    public static var feedYourShelfIsEmptyFollow: String { I18n.t("feed.your_shelf_is_empty_follow") }
    public static var followActionFailed: String { I18n.t("follow.action_failed") }
    public static var followAllArtistsYouFollowAre: String { I18n.t("follow.all_artists_you_follow_are") }
    public static var followCouldnTLoadTheList: String { I18n.t("follow.couldn_t_load_the_list") }
    public static var followFeedWorksListMissing: String { I18n.t("follow.feed_works_list_missing") }
    public static var followFollow: String { I18n.t("follow.follow") }
    public static var followFollowing: String { I18n.t("follow.following") }
    public static var followFollowing2: String { I18n.t("follow.following_2") }
    public static var followFollowingListMissing: String { I18n.t("follow.following_list_missing") }
    public static var followGoToSettings: String { I18n.t("follow.go_to_settings") }
    public static var followInvalidFeedData: String { I18n.t("follow.invalid_feed_data") }
    public static var followInvalidFeedResponseFormat: String { I18n.t("follow.invalid_feed_response_format") }
    public static var followInvalidFollowingListData: String { I18n.t("follow.invalid_following_list_data") }
    public static var followInvalidFollowingListResponseFormat: String { I18n.t("follow.invalid_following_list_response_format") }
    public static var followInvalidPageNumber: String { I18n.t("follow.invalid_page_number") }
    public static var followNoAuthorsFollowedHereYet: String { I18n.t("follow.no_authors_followed_here_yet") }
    public static var followPrivate: String { I18n.t("follow.private") }
    public static var followRefreshFollowingList: String { I18n.t("follow.refresh_following_list") }
    public static var followSignInFromSettingsFirst: String { I18n.t("follow.sign_in_from_settings_first") }
    public static var followSignInToFollow: String { I18n.t("follow.sign_in_to_follow") }
    public static var followSignInToPixivTo: String { I18n.t("follow.sign_in_to_pixiv_to") }
    public static var followUnknownUid: String { I18n.t("follow.unknown_uid") }
    public static var followYouVeReachedTheEnd: String { I18n.t("follow.you_ve_reached_the_end") }
    public static var followYourSettingsHideTheseWorks: String { I18n.t("follow.your_settings_hide_these_works") }
    public static var historyClearHistory: String { I18n.t("history.clear_history") }
    public static var historyClearHistory2: String { I18n.t("history.clear_history_2") }
    public static var historyHistory: String { I18n.t("history.history") }
    public static var historyNoBrowsingHistoryYet: String { I18n.t("history.no_browsing_history_yet") }
    public static var historyNovelReadingProgressWillAlso: String { I18n.t("history.novel_reading_progress_will_also") }
    public static func historyReadToParagraph(_ arg0: String, _ arg1: String) -> String { I18n.f("history.read_to_paragraph", arg0, arg1) }
    public static var logAfterStartingPageVisitsSearches: String { I18n.t("log.after_starting_page_visits_searches") }
    public static var logClearAllLogs: String { I18n.t("log.clear_all_logs") }
    public static var logClearAllLogs2: String { I18n.t("log.clear_all_logs_2") }
    public static var logDeletedLogsCannotBeRecovered: String { I18n.t("log.deleted_logs_cannot_be_recovered") }
    public static var logFeatureLogRecording: String { I18n.t("log.feature_log_recording") }
    public static var logGenerateAndShareAllLogs: String { I18n.t("log.generate_and_share_all_logs") }
    public static var logLogFiles: String { I18n.t("log.log_files") }
    public static var logLogsStayOnThisDevice: String { I18n.t("log.logs_stay_on_this_device") }
    public static var logNoLogEntriesYet: String { I18n.t("log.no_log_entries_yet") }
    public static var logNoLogFilesYet: String { I18n.t("log.no_log_files_yet") }
    public static var logNotRecording: String { I18n.t("log.not_recording") }
    public static var logRecentActivity: String { I18n.t("log.recent_activity") }
    public static var logRecordingFeatureLog: String { I18n.t("log.recording_feature_log") }
    public static var logShareAllLogFiles: String { I18n.t("log.share_all_log_files") }
    public static var logShareCurrent: String { I18n.t("log.share_current") }
    public static var logStartRecording: String { I18n.t("log.start_recording") }
    public static var logStopRecording: String { I18n.t("log.stop_recording") }
    public static var muteAddMutedTagManually: String { I18n.t("mute.add_muted_tag_manually") }
    public static var muteEnterATagToMute: String { I18n.t("mute.enter_a_tag_to_mute") }
    public static var muteManageMutes: String { I18n.t("mute.manage_mutes") }
    public static var muteMutedArtists: String { I18n.t("mute.muted_artists") }
    public static var muteMutedNovels: String { I18n.t("mute.muted_novels") }
    public static var muteMutedTags: String { I18n.t("mute.muted_tags") }
    public static var muteMutedWorks: String { I18n.t("mute.muted_works") }
    public static var muteNoMutedWorksArtistsOr: String { I18n.t("mute.no_muted_works_artists_or") }
    public static var muteTagCannotBeEmpty: String { I18n.t("mute.tag_cannot_be_empty") }
    public static var muteThisTagIsAlreadyMuted: String { I18n.t("mute.this_tag_is_already_muted") }
    public static var notifyBackgroundBatterySaving: String { I18n.t("notify.background_battery_saving") }
    public static var notifyBackgroundCheckFrequency: String { I18n.t("notify.background_check_frequency") }
    public static var notifyCheckInTheBackgroundAnd: String { I18n.t("notify.check_in_the_background_and") }
    public static var notifyDownloadNotifications: String { I18n.t("notify.download_notifications") }
    public static var notifyEvery2HoursRecommended: String { I18n.t("notify.every_2_hours_recommended") }
    public static var notifyEvery30Minutes: String { I18n.t("notify.every_30_minutes") }
    public static var notifyEvery4Hours: String { I18n.t("notify.every_4_hours") }
    public static var notifyEveryHour: String { I18n.t("notify.every_hour") }
    public static var notifyFollowedSeries: String { I18n.t("notify.followed_series") }
    public static func notifyFollowedSeriesUpdated(_ count: Int) -> String { I18n.f("notify.followed_series_updated", count) }
    public static func notifyFollowedSeriesUpdated(_ count: Int64) -> String { I18n.f("notify.followed_series_updated", count) }
    public static var notifyFromPixiv: String { I18n.t("notify.from_pixiv") }
    public static var notifyFromThisApp: String { I18n.t("notify.from_this_app") }
    public static var notifyGetNotifiedWhenASeries: String { I18n.t("notify.get_notified_when_a_series") }
    public static var notifyGetNotifiedWhenAnArtist: String { I18n.t("notify.get_notified_when_an_artist") }
    public static var notifyGetNotifiedWhenTheApp: String { I18n.t("notify.get_notified_when_the_app") }
    public static func notifyLabel(_ arg0: String, _ arg1: String) -> String { I18n.f("notify.label", arg0, arg1) }
    public static func notifyLabel2(_ arg0: String) -> String { I18n.f("notify.label_2", arg0) }
    public static func notifyLabel2(_ arg0: Int) -> String { I18n.f("notify.label_2", arg0) }
    public static func notifyLabel2(_ arg0: Int64) -> String { I18n.f("notify.label_2", arg0) }
    public static func notifyLabel3(_ arg0: String, _ arg1: String) -> String { I18n.f("notify.label_3", arg0, arg1) }
    public static var notifyLogInFirstAndI: String { I18n.t("notify.log_in_first_and_i") }
    public static var notifyLongerIntervalsSaveMoreBattery: String { I18n.t("notify.longer_intervals_save_more_battery") }
    public static func notifyNewPixivisionFeatures(_ count: Int) -> String { I18n.f("notify.new_pixivision_features", count) }
    public static func notifyNewPixivisionFeatures(_ count: Int64) -> String { I18n.f("notify.new_pixivision_features", count) }
    public static var notifyNewPixivisionFeatures2: String { I18n.t("notify.new_pixivision_features_2") }
    public static func notifyNewWorksFrom(_ arg0: String) -> String { I18n.f("notify.new_works_from", arg0) }
    public static func notifyNewWorksFrom(_ arg0: Int) -> String { I18n.f("notify.new_works_from", arg0) }
    public static func notifyNewWorksFrom(_ arg0: Int64) -> String { I18n.f("notify.new_works_from", arg0) }
    public static func notifyNewWorksFromFollowedArtists(_ count: Int) -> String { I18n.f("notify.new_works_from_followed_artists", count) }
    public static func notifyNewWorksFromFollowedArtists(_ count: Int64) -> String { I18n.f("notify.new_works_from_followed_artists", count) }
    public static var notifyNewWorksFromFollowedArtists2: String { I18n.t("notify.new_works_from_followed_artists_2") }
    public static var notifyNotificationPermissionIsOffEnable: String { I18n.t("notify.notification_permission_is_off_enable") }
    public static var notifyNotifications: String { I18n.t("notify.notifications") }
    public static var notifyNotifyWhenTheDownloadQueue: String { I18n.t("notify.notify_when_the_download_queue") }
    public static var notifyOnlyCheckOnWiFi: String { I18n.t("notify.only_check_on_wi_fi") }
    public static var notifyOpenSettings: String { I18n.t("notify.open_settings") }
    public static var notifyPauseBackgroundChecksAndNotifications: String { I18n.t("notify.pause_background_checks_and_notifications") }
    public static func notifyPexiovVIsAvailable(_ arg0: String) -> String { I18n.f("notify.pexiov_v_is_available", arg0) }
    public static func notifyPexiovVIsAvailable(_ arg0: Int) -> String { I18n.f("notify.pexiov_v_is_available", arg0) }
    public static func notifyPexiovVIsAvailable(_ arg0: Int64) -> String { I18n.f("notify.pexiov_v_is_available", arg0) }
    public static var notifyQuietHours230007: String { I18n.t("notify.quiet_hours_23_00_07") }
    public static var notifySeriesUpdates: String { I18n.t("notify.series_updates") }
    public static var notifySkipBackgroundPollingOnMobile: String { I18n.t("notify.skip_background_polling_on_mobile") }
    public static var notifyTapToSeeWhatS: String { I18n.t("notify.tap_to_see_what_s") }
    public static var notifyUpdateNotifications: String { I18n.t("notify.update_notifications") }
    public static func notifyUpdated(_ arg0: String) -> String { I18n.f("notify.updated", arg0) }
    public static func notifyUpdated(_ arg0: Int) -> String { I18n.f("notify.updated", arg0) }
    public static func notifyUpdated(_ arg0: Int64) -> String { I18n.f("notify.updated", arg0) }
    public static var novelAddBookmarkOnThisPage: String { I18n.t("novel.add_bookmark_on_this_page") }
    public static var novelAmber: String { I18n.t("novel.amber") }
    public static var novelBilingualView: String { I18n.t("novel.bilingual_view") }
    public static var novelBold: String { I18n.t("novel.bold") }
    public static func novelBookmarks(_ count: Int) -> String { I18n.f("novel.bookmarks", count) }
    public static func novelBookmarks(_ count: Int64) -> String { I18n.f("novel.bookmarks", count) }
    public static var novelBookmarks2: String { I18n.t("novel.bookmarks_2") }
    public static func novelChapter(_ arg0: String) -> String { I18n.f("novel.chapter", arg0) }
    public static func novelChapter(_ arg0: Int) -> String { I18n.f("novel.chapter", arg0) }
    public static func novelChapter(_ arg0: Int64) -> String { I18n.f("novel.chapter", arg0) }
    public static var novelCharacters: String { I18n.t("novel.characters") }
    public static var novelCollapse: String { I18n.t("novel.collapse") }
    public static var novelContents: String { I18n.t("novel.contents") }
    public static var novelCouldnTLoad: String { I18n.t("novel.couldn_t_load") }
    public static func novelDelete(_ arg0: String) -> String { I18n.f("novel.delete", arg0) }
    public static func novelDelete(_ arg0: Int) -> String { I18n.f("novel.delete", arg0) }
    public static func novelDelete(_ arg0: Int64) -> String { I18n.f("novel.delete", arg0) }
    public static var novelDeleteBookmarks: String { I18n.t("novel.delete_bookmarks") }
    public static var novelDisplay: String { I18n.t("novel.display") }
    public static var novelFailedToLoadTheText: String { I18n.t("novel.failed_to_load_the_text") }
    public static var novelFirstLineIndent: String { I18n.t("novel.first_line_indent") }
    public static var novelFollow: String { I18n.t("novel.follow") }
    public static var novelFont: String { I18n.t("novel.font") }
    public static var novelFontSize: String { I18n.t("novel.font_size") }
    public static var novelHorizontalMargins: String { I18n.t("novel.horizontal_margins") }
    public static var novelHorizontalPaging: String { I18n.t("novel.horizontal_paging") }
    public static var novelIllustration: String { I18n.t("novel.illustration") }
    public static func novelIllustrationPid(_ arg0: String) -> String { I18n.f("novel.illustration_pid", arg0) }
    public static func novelIllustrationPid(_ arg0: Int) -> String { I18n.f("novel.illustration_pid", arg0) }
    public static func novelIllustrationPid(_ arg0: Int64) -> String { I18n.f("novel.illustration_pid", arg0) }
    public static func novelIllustrationPidPage(_ arg0: String, _ arg1: String) -> String { I18n.f("novel.illustration_pid_page", arg0, arg1) }
    public static var novelIvory: String { I18n.t("novel.ivory") }
    public static func novelJumpToSection(_ arg0: String) -> String { I18n.f("novel.jump_to_section", arg0) }
    public static func novelJumpToSection(_ arg0: Int) -> String { I18n.f("novel.jump_to_section", arg0) }
    public static func novelJumpToSection(_ arg0: Int64) -> String { I18n.f("novel.jump_to_section", arg0) }
    public static var novelKeepScreenOn: String { I18n.t("novel.keep_screen_on") }
    public static var novelLarge: String { I18n.t("novel.large") }
    public static var novelLight: String { I18n.t("novel.light") }
    public static func novelLikeSyncFailedLocalState(_ arg0: String) -> String { I18n.f("novel.like_sync_failed_local_state", arg0) }
    public static func novelLikeSyncFailedLocalState(_ arg0: Int) -> String { I18n.f("novel.like_sync_failed_local_state", arg0) }
    public static func novelLikeSyncFailedLocalState(_ arg0: Int64) -> String { I18n.f("novel.like_sync_failed_local_state", arg0) }
    public static var novelLineSpacing: String { I18n.t("novel.line_spacing") }
    public static var novelLinkCopied: String { I18n.t("novel.link_copied") }
    public static var novelLoadingText: String { I18n.t("novel.loading_text") }
    public static var novelLoose: String { I18n.t("novel.loose") }
    public static var novelMargins: String { I18n.t("novel.margins") }
    public static var novelMedium: String { I18n.t("novel.medium") }
    public static var novelMidnight: String { I18n.t("novel.midnight") }
    public static func novelMin(_ arg0: String) -> String { I18n.f("novel.min", arg0) }
    public static func novelMin(_ arg0: Int) -> String { I18n.f("novel.min", arg0) }
    public static func novelMin(_ arg0: Int64) -> String { I18n.f("novel.min", arg0) }
    public static var novelMistBlue: String { I18n.t("novel.mist_blue") }
    public static var novelMore: String { I18n.t("novel.more") }
    public static var novelMute: String { I18n.t("novel.mute") }
    public static var novelMuteThisNovel: String { I18n.t("novel.mute_this_novel") }
    public static var novelNextPage: String { I18n.t("novel.next_page") }
    public static var novelNight: String { I18n.t("novel.night") }
    public static var novelOriginalOnly: String { I18n.t("novel.original_only") }
    public static var novelPageMode: String { I18n.t("novel.page_mode") }
    public static var novelPaper: String { I18n.t("novel.paper") }
    public static var novelPaper2: String { I18n.t("novel.paper_2") }
    public static var novelParagraphSpacing: String { I18n.t("novel.paragraph_spacing") }
    public static func novelParagraphsLeftToTranslate(_ count: Int) -> String { I18n.f("novel.paragraphs_left_to_translate", count) }
    public static func novelParagraphsLeftToTranslate(_ count: Int64) -> String { I18n.f("novel.paragraphs_left_to_translate", count) }
    public static var novelParchment: String { I18n.t("novel.parchment") }
    public static var novelPreviousPage: String { I18n.t("novel.previous_page") }
    public static var novelPrologue: String { I18n.t("novel.prologue") }
    public static var novelReaderSettings: String { I18n.t("novel.reader_settings") }
    public static var novelReading: String { I18n.t("novel.reading") }
    public static var novelRegular: String { I18n.t("novel.regular") }
    public static var novelRemoveBookmarkOnThisPage: String { I18n.t("novel.remove_bookmark_on_this_page") }
    public static var novelReset: String { I18n.t("novel.reset") }
    public static var novelRubyEmphasisMarks: String { I18n.t("novel.ruby_emphasis_marks") }
    public static var novelSage: String { I18n.t("novel.sage") }
    public static var novelSakura: String { I18n.t("novel.sakura") }
    public static var novelSans: String { I18n.t("novel.sans") }
    public static var novelSaveAsTxt: String { I18n.t("novel.save_as_txt") }
    public static var novelSavedToFilesPexiovNexiopixiv: String { I18n.t("novel.saved_to_files_pexiov_nexiopixiv") }
    public static func novelSection(_ arg0: String) -> String { I18n.f("novel.section", arg0) }
    public static func novelSection(_ arg0: Int) -> String { I18n.f("novel.section", arg0) }
    public static func novelSection(_ arg0: Int64) -> String { I18n.f("novel.section", arg0) }
    public static var novelSemibold: String { I18n.t("novel.semibold") }
    public static func novelSeries(_ arg0: String) -> String { I18n.f("novel.series", arg0) }
    public static func novelSeries(_ arg0: Int) -> String { I18n.f("novel.series", arg0) }
    public static func novelSeries(_ arg0: Int64) -> String { I18n.f("novel.series", arg0) }
    public static var novelSerif: String { I18n.t("novel.serif") }
    public static var novelShow: String { I18n.t("novel.show") }
    public static var novelSmall: String { I18n.t("novel.small") }
    public static var novelStandard: String { I18n.t("novel.standard") }
    public static var novelStartReading: String { I18n.t("novel.start_reading") }
    public static var novelSynopsis: String { I18n.t("novel.synopsis") }
    public static var novelSystem: String { I18n.t("novel.system") }
    public static var novelTheTextIsnTReady: String { I18n.t("novel.the_text_isn_t_ready") }
    public static var novelThisNovelHasNoChapters: String { I18n.t("novel.this_novel_has_no_chapters") }
    public static var novelThisNovelIsMuted: String { I18n.t("novel.this_novel_is_muted") }
    public static var novelTight: String { I18n.t("novel.tight") }
    public static var novelTranslatedAndCached: String { I18n.t("novel.translated_and_cached") }
    public static func novelTranslating(_ arg0: String, _ arg1: String) -> String { I18n.f("novel.translating", arg0, arg1) }
    public static var novelTranslationFailedTryAgainLater: String { I18n.t("novel.translation_failed_try_again_later") }
    public static func novelTranslationIncomplete(_ arg0: String) -> String { I18n.f("novel.translation_incomplete", arg0) }
    public static func novelTranslationIncomplete(_ arg0: Int) -> String { I18n.f("novel.translation_incomplete", arg0) }
    public static func novelTranslationIncomplete(_ arg0: Int64) -> String { I18n.f("novel.translation_incomplete", arg0) }
    public static var novelTranslationOnly: String { I18n.t("novel.translation_only") }
    public static var novelTypography: String { I18n.t("novel.typography") }
    public static var novelVerticalMargins: String { I18n.t("novel.vertical_margins") }
    public static var novelVerticalScroll: String { I18n.t("novel.vertical_scroll") }
    public static var novelWeight: String { I18n.t("novel.weight") }
    public static var onboardingAddedToLocalFavoritesTap: String { I18n.t("onboarding.added_to_local_favorites_tap") }
    public static var onboardingAppearance: String { I18n.t("onboarding.appearance") }
    public static var onboardingBeforeYouStart: String { I18n.t("onboarding.before_you_start") }
    public static var onboardingBookmarkGestures: String { I18n.t("onboarding.bookmark_gestures") }
    public static var onboardingChooseLanguage: String { I18n.t("onboarding.choose_language") }
    public static var onboardingDragTheTabBar: String { I18n.t("onboarding.drag_the_tab_bar") }
    public static var onboardingExitGuide: String { I18n.t("onboarding.exit_guide") }
    public static var onboardingForMultiPageMangaSwitch: String { I18n.t("onboarding.for_multi_page_manga_switch") }
    public static var onboardingGetStarted: String { I18n.t("onboarding.get_started") }
    public static var onboardingGridColumns: String { I18n.t("onboarding.grid_columns") }
    public static var onboardingHaptics: String { I18n.t("onboarding.haptics") }
    public static var onboardingHeartButtonTryTappingAnd: String { I18n.t("onboarding.heart_button_try_tapping_and") }
    public static var onboardingHoldTheBottomPillAnd: String { I18n.t("onboarding.hold_the_bottom_pill_and") }
    public static var onboardingHoldingOpenedBookmarkEditingWhere: String { I18n.t("onboarding.holding_opened_bookmark_editing_where") }
    public static var onboardingIUnderstandAndAgreeTo: String { I18n.t("onboarding.i_understand_and_agree_to") }
    public static var onboardingInTheViewerPinchTo: String { I18n.t("onboarding.in_the_viewer_pinch_to") }
    public static var onboardingLanguage: String { I18n.t("onboarding.language") }
    public static var onboardingLightHapticFeedbackWhenDragging: String { I18n.t("onboarding.light_haptic_feedback_when_dragging") }
    public static var onboardingLocalData: String { I18n.t("onboarding.local_data") }
    public static var onboardingN2Columns: String { I18n.t("onboarding.n_2_columns") }
    public static var onboardingN3Columns: String { I18n.t("onboarding.n_3_columns") }
    public static var onboardingN4Columns: String { I18n.t("onboarding.n_4_columns") }
    public static var onboardingN5Columns: String { I18n.t("onboarding.n_5_columns") }
    public static var onboardingNext: String { I18n.t("onboarding.next") }
    public static var onboardingOn: String { I18n.t("onboarding.on") }
    public static var onboardingOptionalFeatures: String { I18n.t("onboarding.optional_features") }
    public static var onboardingOptionalFeaturesLikeAiTranslation: String { I18n.t("onboarding.optional_features_like_ai_translation") }
    public static var onboardingPexiovIsAThirdParty: String { I18n.t("onboarding.pexiov_is_a_third_party") }
    public static var onboardingPickAThemeAndLayout: String { I18n.t("onboarding.pick_a_theme_and_layout") }
    public static var onboardingPinchToZoom: String { I18n.t("onboarding.pinch_to_zoom") }
    public static var onboardingPixivTermsOfUse: String { I18n.t("onboarding.pixiv_terms_of_use") }
    public static var onboardingPrevious: String { I18n.t("onboarding.previous") }
    public static var onboardingPrivacyPolicy: String { I18n.t("onboarding.privacy_policy") }
    public static var onboardingSingleColumn: String { I18n.t("onboarding.single_column") }
    public static var onboardingSkip: String { I18n.t("onboarding.skip") }
    public static var onboardingStartPage: String { I18n.t("onboarding.start_page") }
    public static var onboardingTapTheHeartToSave: String { I18n.t("onboarding.tap_the_heart_to_save") }
    public static var onboardingTapToSaveHoldTo: String { I18n.t("onboarding.tap_to_save_hold_to") }
    public static var onboardingThemeMode: String { I18n.t("onboarding.theme_mode") }
    public static var onboardingThisPageWillOpenOn: String { I18n.t("onboarding.this_page_will_open_on") }
    public static var onboardingVerticalReading: String { I18n.t("onboarding.vertical_reading") }
    public static var onboardingYouReAllSetLet: String { I18n.t("onboarding.you_re_all_set_let") }
    public static var onboardingYourSignInTokenIs: String { I18n.t("onboarding.your_sign_in_token_is") }
    public static var pixivisionArticleTags: String { I18n.t("pixivision.article_tags") }
    public static func pixivisionArtwork(_ arg0: String) -> String { I18n.f("pixivision.artwork", arg0) }
    public static func pixivisionArtwork(_ arg0: Int) -> String { I18n.f("pixivision.artwork", arg0) }
    public static func pixivisionArtwork(_ arg0: Int64) -> String { I18n.f("pixivision.artwork", arg0) }
    public static var pixivisionCouldnTLoadTheArticle: String { I18n.t("pixivision.couldn_t_load_the_article") }
    public static var pixivisionFeatures: String { I18n.t("pixivision.features") }
    public static var pixivisionMangaFeature: String { I18n.t("pixivision.manga_feature") }
    public static var pixivisionOpenInBrowser: String { I18n.t("pixivision.open_in_browser") }
    public static var pixivisionOriginalPixivision: String { I18n.t("pixivision.original_pixivision") }
    public static var pixivisionRelatedFeatures: String { I18n.t("pixivision.related_features") }
    public static var pixivisionShareFeature: String { I18n.t("pixivision.share_feature") }
    public static var rankingAllR18RankingItems: String { I18n.t("ranking.all_r_18_ranking_items") }
    public static var rankingCheckR18R18g: String { I18n.t("ranking.check_r_18_r_18g") }
    public static var rankingCollapsed: String { I18n.t("ranking.collapsed") }
    public static var rankingNoWorksToShowWith: String { I18n.t("ranking.no_works_to_show_with") }
    public static var rankingR18Ranking: String { I18n.t("ranking.r_18_ranking") }
    public static var rankingTryAgain: String { I18n.t("ranking.try_again") }
    public static var searchAllPopularResultsLoaded: String { I18n.t("search.all_popular_results_loaded") }
    public static var searchAllRecommendedUsersAreHere: String { I18n.t("search.all_recommended_users_are_here") }
    public static var searchAllTime: String { I18n.t("search.all_time") }
    public static var searchAny: String { I18n.t("search.any") }
    public static func searchAutoTranslatedTo(_ arg0: String) -> String { I18n.f("search.auto_translated_to", arg0) }
    public static func searchAutoTranslatedTo(_ arg0: Int) -> String { I18n.f("search.auto_translated_to", arg0) }
    public static func searchAutoTranslatedTo(_ arg0: Int64) -> String { I18n.f("search.auto_translated_to", arg0) }
    public static var searchBookmarkFilter: String { I18n.t("search.bookmark_filter") }
    public static var searchEndOfList: String { I18n.t("search.end_of_list") }
    public static var searchEnterAKeywordOrSearch: String { I18n.t("search.enter_a_keyword_or_search") }
    public static var searchFewWorksMeetThisThreshold: String { I18n.t("search.few_works_meet_this_threshold") }
    public static var searchFilter: String { I18n.t("search.filter") }
    public static func searchFilterActive(_ arg0: String) -> String { I18n.f("search.filter_active", arg0) }
    public static func searchFilterActive(_ arg0: Int) -> String { I18n.f("search.filter_active", arg0) }
    public static func searchFilterActive(_ arg0: Int64) -> String { I18n.f("search.filter_active", arg0) }
    public static var searchFollowTag: String { I18n.t("search.follow_tag") }
    public static var searchFollowing: String { I18n.t("search.following") }
    public static var searchHoldToDelete: String { I18n.t("search.hold_to_delete") }
    public static var searchInsert: String { I18n.t("search.insert") }
    public static var searchKeywordTagPidArtistName: String { I18n.t("search.keyword_tag_pid_artist_name") }
    public static func searchLabel(_ arg0: String) -> String { I18n.f("search.label", arg0) }
    public static func searchLabel(_ arg0: Int) -> String { I18n.f("search.label", arg0) }
    public static func searchLabel(_ arg0: Int64) -> String { I18n.f("search.label", arg0) }
    public static var searchMatchingArtistsAreMutedOn: String { I18n.t("search.matching_artists_are_muted_on") }
    public static var searchMostPopular: String { I18n.t("search.most_popular") }
    public static var searchMyTags: String { I18n.t("search.my_tags") }
    public static func searchN0k(_ arg0: String) -> String { I18n.f("search.n_0k", arg0) }
    public static func searchN0k(_ arg0: Int) -> String { I18n.f("search.n_0k", arg0) }
    public static func searchN0k(_ arg0: Int64) -> String { I18n.f("search.n_0k", arg0) }
    public static var searchNewestFirst: String { I18n.t("search.newest_first") }
    public static func searchNoArtworkFoundForPid(_ arg0: String) -> String { I18n.f("search.no_artwork_found_for_pid", arg0) }
    public static func searchNoArtworkFoundForPid(_ arg0: Int) -> String { I18n.f("search.no_artwork_found_for_pid", arg0) }
    public static func searchNoArtworkFoundForPid(_ arg0: Int64) -> String { I18n.f("search.no_artwork_found_for_pid", arg0) }
    public static var searchNoMatchingArtists: String { I18n.t("search.no_matching_artists") }
    public static var searchNoMatchingNovels: String { I18n.t("search.no_matching_novels") }
    public static var searchNoMatchingWorks: String { I18n.t("search.no_matching_works") }
    public static var searchNoRecommendedUsersYetCheck: String { I18n.t("search.no_recommended_users_yet_check") }
    public static var searchNoWorksFoundInThe: String { I18n.t("search.no_works_found_in_the") }
    public static var searchNoWorksMatchTheFilters: String { I18n.t("search.no_works_match_the_filters") }
    public static var searchOldestFirst: String { I18n.t("search.oldest_first") }
    public static var searchOnlineSuggestionsAreUnavailableUsing: String { I18n.t("search.online_suggestions_are_unavailable_using") }
    public static var searchPastMonth: String { I18n.t("search.past_month") }
    public static var searchPastWeek: String { I18n.t("search.past_week") }
    public static var searchPastYear: String { I18n.t("search.past_year") }
    public static var searchPickedForYourTasteTap: String { I18n.t("search.picked_for_your_taste_tap") }
    public static var searchPopularTags: String { I18n.t("search.popular_tags") }
    public static var searchR18Only: String { I18n.t("search.r_18_only") }
    public static var searchReachedTheEndNewestFirst: String { I18n.t("search.reached_the_end_newest_first") }
    public static var searchReachedTheEndOfWeb: String { I18n.t("search.reached_the_end_of_web") }
    public static var searchReachedTheEndOldestFirst: String { I18n.t("search.reached_the_end_oldest_first") }
    public static var searchReachedTheEndWithR: String { I18n.t("search.reached_the_end_with_r") }
    public static var searchReachedTheEndWithR2: String { I18n.t("search.reached_the_end_with_r_2") }
    public static var searchRecommendedUsers: String { I18n.t("search.recommended_users") }
    public static var searchRefreshCurrentResults: String { I18n.t("search.refresh_current_results") }
    public static var searchRelatedTags: String { I18n.t("search.related_tags") }
    public static var searchScrollUpForMoreRecommended: String { I18n.t("search.scroll_up_for_more_recommended") }
    public static var searchSearchFurther: String { I18n.t("search.search_further") }
    public static var searchSearchHistory: String { I18n.t("search.search_history") }
    public static var searchSearchingFurther: String { I18n.t("search.searching_further") }
    public static var searchShareTag: String { I18n.t("search.share_tag") }
    public static var searchSignInToUseOnline: String { I18n.t("search.sign_in_to_use_online") }
    public static var searchTapToAddHoldTo: String { I18n.t("search.tap_to_add_hold_to") }
    public static var searchTimeRange: String { I18n.t("search.time_range") }
    public static var searchTop30PopularResultsLoaded: String { I18n.t("search.top_30_popular_results_loaded") }
    public static var searchUsers: String { I18n.t("search.users") }
    public static var searchViewFilter: String { I18n.t("search.view_filter") }
    public static var searchWorks: String { I18n.t("search.works") }
    public static var searchYourSettingsHideAllWorks: String { I18n.t("search.your_settings_hide_all_works") }
    public static var seriesCheckAgain: String { I18n.t("series.check_again") }
    public static var seriesCouldnTAccessSeriesTracking: String { I18n.t("series.couldn_t_access_series_tracking") }
    public static var seriesCouldnTVerifyYourSign: String { I18n.t("series.couldn_t_verify_your_sign") }
    public static var seriesDuplicateFollowRecord: String { I18n.t("series.duplicate_follow_record") }
    public static var seriesFollowReadingProgressMissing: String { I18n.t("series.follow_reading_progress_missing") }
    public static func seriesFollowRecordMissing(_ arg0: String) -> String { I18n.f("series.follow_record_missing", arg0) }
    public static func seriesFollowRecordMissing(_ arg0: Int) -> String { I18n.f("series.follow_record_missing", arg0) }
    public static func seriesFollowRecordMissing(_ arg0: Int64) -> String { I18n.f("series.follow_record_missing", arg0) }
    public static var seriesFollowSeries: String { I18n.t("series.follow_series") }
    public static var seriesFollowedSeries: String { I18n.t("series.followed_series") }
    public static var seriesICouldnTRefreshThis: String { I18n.t("series.i_couldn_t_refresh_this") }
    public static var seriesInvalidFollowRecordFormat: String { I18n.t("series.invalid_follow_record_format") }
    public static var seriesInvalidFollowRecordReadingProgress: String { I18n.t("series.invalid_follow_record_reading_progress") }
    public static var seriesInvalidFollowRecordTimestamp: String { I18n.t("series.invalid_follow_record_timestamp") }
    public static var seriesInvalidFollowRecordType: String { I18n.t("series.invalid_follow_record_type") }
    public static var seriesInvalidSeriesId: String { I18n.t("series.invalid_series_id") }
    public static var seriesInvalidSeriesLatestChapterFormat: String { I18n.t("series.invalid_series_latest_chapter_format") }
    public static var seriesInvalidSeriesPage: String { I18n.t("series.invalid_series_page") }
    public static var seriesInvalidSeriesPageUrl: String { I18n.t("series.invalid_series_page_url") }
    public static var seriesInvalidSeriesPaginationCursor: String { I18n.t("series.invalid_series_pagination_cursor") }
    public static var seriesInvalidSeriesResponseFormat: String { I18n.t("series.invalid_series_response_format") }
    public static var seriesInvalidSeriesUrl: String { I18n.t("series.invalid_series_url") }
    public static var seriesLatestChapterUnavailable: String { I18n.t("series.latest_chapter_unavailable") }
    public static func seriesLatestChapterUnreadUnreadFirst(_ arg0: String, _ arg1: String) -> String { I18n.f("series.latest_chapter_unread_unread_first", arg0, arg1) }
    public static var seriesLetMeCheckForNew: String { I18n.t("series.let_me_check_for_new") }
    public static var seriesMangaSeries: String { I18n.t("series.manga_series") }
    public static var seriesNoWorksToShowCheck: String { I18n.t("series.no_works_to_show_check") }
    public static var seriesNoWorksToShowOn: String { I18n.t("series.no_works_to_show_on") }
    public static var seriesRead: String { I18n.t("series.read") }
    public static var seriesReadLatestChapter: String { I18n.t("series.read_latest_chapter") }
    public static var seriesRereadLatestChapter: String { I18n.t("series.reread_latest_chapter") }
    public static var seriesSeriesDetailsDonTMatch: String { I18n.t("series.series_details_don_t_match") }
    public static var seriesSeriesHasNoNextPage: String { I18n.t("series.series_has_no_next_page") }
    public static var seriesSeriesLatestChapterMismatch: String { I18n.t("series.series_latest_chapter_mismatch") }
    public static var seriesSeriesLatestChapterMissingId: String { I18n.t("series.series_latest_chapter_missing_id") }
    public static var seriesSeriesListIsMissingThe: String { I18n.t("series.series_list_is_missing_the") }
    public static var seriesSeriesPaginationMismatch: String { I18n.t("series.series_pagination_mismatch") }
    public static var seriesSeriesRequestFailed: String { I18n.t("series.series_request_failed") }
    public static var seriesSeriesWorksListMissing: String { I18n.t("series.series_works_list_missing") }
    public static func seriesShowingUnreadTrackedOnThis(_ arg0: String, _ arg1: String) -> String { I18n.f("series.showing_unread_tracked_on_this", arg0, arg1) }
    public static var seriesSignInToPixivFrom: String { I18n.t("series.sign_in_to_pixiv_from") }
    public static var seriesThatSTheLastPage: String { I18n.t("series.that_s_the_last_page") }
    public static var seriesUnfollowSeries: String { I18n.t("series.unfollow_series") }
    public static var seriesUnread: String { I18n.t("series.unread") }
    public static var settingsAStricterTierThanR: String { I18n.t("settings.a_stricter_tier_than_r") }
    public static var settingsAboutPexiov: String { I18n.t("settings.about_pexiov") }
    public static var settingsAccountAgeRestrictionSyncsWith: String { I18n.t("settings.account_age_restriction_syncs_with") }
    public static var settingsAccountDetailsSignInCredentials: String { I18n.t("settings.account_details_sign_in_credentials") }
    public static var settingsAiWorks: String { I18n.t("settings.ai_works") }
    public static var settingsAiWorksSettingSyncedTo: String { I18n.t("settings.ai_works_setting_synced_to") }
    public static var settingsAllowR18ContentAnd: String { I18n.t("settings.allow_r_18_content_and") }
    public static var settingsAppearance: String { I18n.t("settings.appearance") }
    public static var settingsAppearanceDataCacheTranslationAnd: String { I18n.t("settings.appearance_data_cache_translation_and") }
    public static var settingsAppliesOnNextLaunch: String { I18n.t("settings.applies_on_next_launch") }
    public static var settingsAutoSyncLocalFavoritesOn: String { I18n.t("settings.auto_sync_local_favorites_on") }
    public static var settingsCalculating: String { I18n.t("settings.calculating") }
    public static var settingsCheckForUpdatesOnLaunch: String { I18n.t("settings.check_for_updates_on_launch") }
    public static var settingsChooseAStartPageAnd: String { I18n.t("settings.choose_a_start_page_and") }
    public static var settingsClear: String { I18n.t("settings.clear") }
    public static var settingsClearCache: String { I18n.t("settings.clear_cache") }
    public static var settingsClearCache2: String { I18n.t("settings.clear_cache_2") }
    public static var settingsClearFrosted: String { I18n.t("settings.clear_frosted") }
    public static var settingsCollapseCommentsByDefault: String { I18n.t("settings.collapse_comments_by_default") }
    public static var settingsCollapseCommentsFirstOnWork: String { I18n.t("settings.collapse_comments_first_on_work") }
    public static var settingsCompact: String { I18n.t("settings.compact") }
    public static var settingsCouldnTSyncAiWorks: String { I18n.t("settings.couldn_t_sync_ai_works") }
    public static var settingsDark: String { I18n.t("settings.dark") }
    public static var settingsData: String { I18n.t("settings.data") }
    public static func settingsDisabled(_ arg0: String) -> String { I18n.f("settings.disabled", arg0) }
    public static func settingsDisabled(_ arg0: Int) -> String { I18n.f("settings.disabled", arg0) }
    public static func settingsDisabled(_ arg0: Int64) -> String { I18n.f("settings.disabled", arg0) }
    public static func settingsEntriesIncludesNovelProgress(_ count: Int) -> String { I18n.f("settings.entries_includes_novel_progress", count) }
    public static func settingsEntriesIncludesNovelProgress(_ count: Int64) -> String { I18n.f("settings.entries_includes_novel_progress", count) }
    public static var settingsFailedToSaveApiKey: String { I18n.t("settings.failed_to_save_api_key") }
    public static var settingsFailedToSyncViewingSettings: String { I18n.t("settings.failed_to_sync_viewing_settings") }
    public static var settingsFetchAllPrivateBookmarksLocally: String { I18n.t("settings.fetch_all_private_bookmarks_locally") }
    public static var settingsFollowedSeries: String { I18n.t("settings.followed_series") }
    public static var settingsFollowedWorksSeriesPixivisionAnd: String { I18n.t("settings.followed_works_series_pixivision_and") }
    public static func settingsFollowingSeries(_ count: Int) -> String { I18n.f("settings.following_series", count) }
    public static func settingsFollowingSeries(_ count: Int64) -> String { I18n.f("settings.following_series", count) }
    public static var settingsGotATokenPasteIt: String { I18n.t("settings.got_a_token_paste_it") }
    public static var settingsImportPublicBookmarksWithoutUploading: String { I18n.t("settings.import_public_bookmarks_without_uploading") }
    public static func settingsItemsMuted(_ count: Int) -> String { I18n.f("settings.items_muted", count) }
    public static func settingsItemsMuted(_ count: Int64) -> String { I18n.f("settings.items_muted", count) }
    public static var settingsLight: String { I18n.t("settings.light") }
    public static var settingsLiquidGlass: String { I18n.t("settings.liquid_glass") }
    public static var settingsLoadFullSizeImages: String { I18n.t("settings.load_full_size_images") }
    public static var settingsLocalFavoritesWillStayOn: String { I18n.t("settings.local_favorites_will_stay_on") }
    public static var settingsLogInAndCompleteIn: String { I18n.t("settings.log_in_and_complete_in") }
    public static var settingsManuallyRecordActivityAutoRecover: String { I18n.t("settings.manually_record_activity_auto_recover") }
    public static var settingsNameSavedFilesAfterThe: String { I18n.t("settings.name_saved_files_after_the") }
    public static var settingsNoDownloadsYet: String { I18n.t("settings.no_downloads_yet") }
    public static var settingsNoMutedWorksArtistsOr: String { I18n.t("settings.no_muted_works_artists_or") }
    public static var settingsNone: String { I18n.t("settings.none") }
    public static var settingsOnSignInSaveLocal: String { I18n.t("settings.on_sign_in_save_local") }
    public static var settingsOnlyNotifyAboutNewVersions: String { I18n.t("settings.only_notify_about_new_versions") }
    public static var settingsOpenYourShelfAndI: String { I18n.t("settings.open_your_shelf_and_i") }
    public static var settingsPixivNetSRankingPhp: String { I18n.t("settings.pixiv_net_s_ranking_php") }
    public static var settingsPixivWebViewingSettings: String { I18n.t("settings.pixiv_web_viewing_settings") }
    public static var settingsPremium: String { I18n.t("settings.premium") }
    public static func settingsPublicBookmarksSynced(_ arg0: String) -> String { I18n.f("settings.public_bookmarks_synced", arg0) }
    public static func settingsPublicBookmarksSynced(_ arg0: Int) -> String { I18n.f("settings.public_bookmarks_synced", arg0) }
    public static func settingsPublicBookmarksSynced(_ arg0: Int64) -> String { I18n.f("settings.public_bookmarks_synced", arg0) }
    public static var settingsR18Works: String { I18n.t("settings.r_18_works") }
    public static var settingsR18gWorks: String { I18n.t("settings.r_18g_works") }
    public static var settingsRankingSource: String { I18n.t("settings.ranking_source") }
    public static var settingsRelaxed: String { I18n.t("settings.relaxed") }
    public static var settingsRowHeight: String { I18n.t("settings.row_height") }
    public static var settingsSaveDownloadsToTheApp: String { I18n.t("settings.save_downloads_to_the_app") }
    public static var settingsSavedAsArtistTitleId: String { I18n.t("settings.saved_as_artist_title_id") }
    public static var settingsSavingLocalFavoritesAsPrivate: String { I18n.t("settings.saving_local_favorites_as_private") }
    public static var settingsSearchShowsR18Works: String { I18n.t("settings.search_shows_r_18_works") }
    public static var settingsSeeCreatorsYouFollowOn: String { I18n.t("settings.see_creators_you_follow_on") }
    public static var settingsSeeRecentWorksByArtists: String { I18n.t("settings.see_recent_works_by_artists") }
    public static var settingsSeparateFoldersByType: String { I18n.t("settings.separate_folders_by_type") }
    public static var settingsSetupGuide: String { I18n.t("settings.setup_guide") }
    public static func settingsSetupIncomplete(_ arg0: String) -> String { I18n.f("settings.setup_incomplete", arg0) }
    public static func settingsSetupIncomplete(_ arg0: Int) -> String { I18n.f("settings.setup_incomplete", arg0) }
    public static func settingsSetupIncomplete(_ arg0: Int64) -> String { I18n.f("settings.setup_incomplete", arg0) }
    public static var settingsSignInFirstToView: String { I18n.t("settings.sign_in_first_to_view") }
    public static var settingsSignOut: String { I18n.t("settings.sign_out") }
    public static var settingsSignOut2: String { I18n.t("settings.sign_out_2") }
    public static var settingsSignOut3: String { I18n.t("settings.sign_out_3") }
    public static var settingsSignedIn: String { I18n.t("settings.signed_in") }
    public static var settingsSoftGlass: String { I18n.t("settings.soft_glass") }
    public static var settingsSyncBookmarksUnlockR18: String { I18n.t("settings.sync_bookmarks_unlock_r_18") }
    public static var settingsSyncFailedExistingBookmarksWere: String { I18n.t("settings.sync_failed_existing_bookmarks_were") }
    public static var settingsSyncPrivateBookmarks: String { I18n.t("settings.sync_private_bookmarks") }
    public static var settingsSyncPublicBookmarks: String { I18n.t("settings.sync_public_bookmarks") }
    public static func settingsSyncedPrivateBookmarks(_ arg0: String) -> String { I18n.f("settings.synced_private_bookmarks", arg0) }
    public static func settingsSyncedPrivateBookmarks(_ arg0: Int) -> String { I18n.f("settings.synced_private_bookmarks", arg0) }
    public static func settingsSyncedPrivateBookmarks(_ arg0: Int64) -> String { I18n.f("settings.synced_private_bookmarks", arg0) }
    public static var settingsSyncingPrivateBookmarks: String { I18n.t("settings.syncing_private_bookmarks") }
    public static var settingsSyncingPublicBookmarks: String { I18n.t("settings.syncing_public_bookmarks") }
    public static var settingsThisRemovesTranslationAndImage: String { I18n.t("settings.this_removes_translation_and_image") }
    public static func settingsTranslationsMangaPagesImageCache(_ arg0: String, _ arg1: String, _ arg2: String, _ arg3: String, _ arg4: String) -> String { I18n.f("settings.translations_manga_pages_image_cache", arg0, arg1, arg2, arg3, arg4) }
    public static var settingsTurnOffToFilterOut: String { I18n.t("settings.turn_off_to_filter_out") }
    public static var settingsUse1200pxLongEdgeImages: String { I18n.t("settings.use_1200px_long_edge_images") }
    public static var settingsViewAccountDetails: String { I18n.t("settings.view_account_details") }
    public static var settingsViewingSettingsSyncedToPixiv: String { I18n.t("settings.viewing_settings_synced_to_pixiv") }
    public static var settingsWebCollectionsArtAndNovels: String { I18n.t("settings.web_collections_art_and_novels") }
    public static func settingsWorks(_ count: Int) -> String { I18n.f("settings.works", count) }
    public static func settingsWorks(_ count: Int64) -> String { I18n.f("settings.works", count) }
    public static var ugoiraCorruptedUgoiraArchiveDirectory: String { I18n.t("ugoira.corrupted_ugoira_archive_directory") }
    public static var ugoiraCorruptedUgoiraArchiveEntry: String { I18n.t("ugoira.corrupted_ugoira_archive_entry") }
    public static var ugoiraCouldnTExtractUgoiraArchive: String { I18n.t("ugoira.couldn_t_extract_ugoira_archive") }
    public static var ugoiraCouldnTRequestUgoiraMetadata: String { I18n.t("ugoira.couldn_t_request_ugoira_metadata") }
    public static var ugoiraICouldnTLoadThe: String { I18n.t("ugoira.i_couldn_t_load_the") }
    public static var ugoiraInvalidUgoiraArchiveFormat: String { I18n.t("ugoira.invalid_ugoira_archive_format") }
    public static var ugoiraInvalidUgoiraArchiveUrl: String { I18n.t("ugoira.invalid_ugoira_archive_url") }
    public static var ugoiraInvalidUgoiraDimensions: String { I18n.t("ugoira.invalid_ugoira_dimensions") }
    public static var ugoiraInvalidUgoiraFrameData: String { I18n.t("ugoira.invalid_ugoira_frame_data") }
    public static var ugoiraInvalidUgoiraFrameFilename: String { I18n.t("ugoira.invalid_ugoira_frame_filename") }
    public static var ugoiraInvalidUgoiraFrameList: String { I18n.t("ugoira.invalid_ugoira_frame_list") }
    public static var ugoiraInvalidUgoiraMetadataFormat: String { I18n.t("ugoira.invalid_ugoira_metadata_format") }
    public static func ugoiraMissingUgoiraFrame(_ arg0: String) -> String { I18n.f("ugoira.missing_ugoira_frame", arg0) }
    public static func ugoiraMissingUgoiraFrame(_ arg0: Int) -> String { I18n.f("ugoira.missing_ugoira_frame", arg0) }
    public static func ugoiraMissingUgoiraFrame(_ arg0: Int64) -> String { I18n.f("ugoira.missing_ugoira_frame", arg0) }
    public static var ugoiraUgoiraArchiveContainsAnUnknown: String { I18n.t("ugoira.ugoira_archive_contains_an_unknown") }
    public static var ugoiraUgoiraArchiveIsEncrypted: String { I18n.t("ugoira.ugoira_archive_is_encrypted") }
    public static var ugoiraUgoiraArchiveIsMissingFrames: String { I18n.t("ugoira.ugoira_archive_is_missing_frames") }
    public static var ugoiraUgoiraArchiveTooLarge: String { I18n.t("ugoira.ugoira_archive_too_large") }
    public static var ugoiraUgoiraFrameChecksumFailed: String { I18n.t("ugoira.ugoira_frame_checksum_failed") }
    public static var ugoiraUgoiraFrameSizeMismatch: String { I18n.t("ugoira.ugoira_frame_size_mismatch") }
    public static var ugoiraUgoiraFrameTooLarge: String { I18n.t("ugoira.ugoira_frame_too_large") }
    public static var ugoiraUgoiraMetadataMissing: String { I18n.t("ugoira.ugoira_metadata_missing") }
    public static var ugoiraUgoiraMetadataTooLarge: String { I18n.t("ugoira.ugoira_metadata_too_large") }
    public static var ugoiraUnsupportedUgoiraCompressionMethod: String { I18n.t("ugoira.unsupported_ugoira_compression_method") }
    public static var userAllWorksAreHere: String { I18n.t("user.all_works_are_here") }
    public static func userArtist(_ arg0: String) -> String { I18n.f("user.artist", arg0) }
    public static func userArtist(_ arg0: Int) -> String { I18n.f("user.artist", arg0) }
    public static func userArtist(_ arg0: Int64) -> String { I18n.f("user.artist", arg0) }
    public static func userFollowing(_ arg0: String) -> String { I18n.f("user.following", arg0) }
    public static func userFollowing(_ arg0: Int) -> String { I18n.f("user.following", arg0) }
    public static func userFollowing(_ arg0: Int64) -> String { I18n.f("user.following", arg0) }
    public static var userNoNovelsUnderCurrentFilters: String { I18n.t("user.no_novels_under_current_filters") }
    public static var userSignInToLoadThis: String { I18n.t("user.sign_in_to_load_this") }
    public static var userThisArtistHasNoPublic: String { I18n.t("user.this_artist_has_no_public") }
    public static var userThisArtistHasNoPublic2: String { I18n.t("user.this_artist_has_no_public_2") }
    public static var userThisArtistHasNoPublic3: String { I18n.t("user.this_artist_has_no_public_3") }
    public static var userThisArtistIsMuted: String { I18n.t("user.this_artist_is_muted") }
    public static func userWorks(_ arg0: String) -> String { I18n.f("user.works", arg0) }
    public static func userWorks(_ arg0: Int) -> String { I18n.f("user.works", arg0) }
    public static func userWorks(_ arg0: Int64) -> String { I18n.f("user.works", arg0) }
    public static var webCannotConnectToPixivWeb: String { I18n.t("web.cannot_connect_to_pixiv_web") }
    public static var webFailedToLoadWebPage: String { I18n.t("web.failed_to_load_web_page") }
    public static var webInAppWeb: String { I18n.t("web.in_app_web") }
    public static func webInAppWebLoginIs(_ arg0: String) -> String { I18n.f("web.in_app_web_login_is", arg0) }
    public static func webInAppWebLoginIs(_ arg0: Int) -> String { I18n.f("web.in_app_web_login_is", arg0) }
    public static func webInAppWebLoginIs(_ arg0: Int64) -> String { I18n.f("web.in_app_web_login_is", arg0) }
    public static var webInvalidApiPath: String { I18n.t("web.invalid_api_path") }
    public static var webLoginStateChangedTryAgain: String { I18n.t("web.login_state_changed_try_again") }
    public static func webOperationFailedHttp(_ arg0: String) -> String { I18n.f("web.operation_failed_http", arg0) }
    public static func webOperationFailedHttp(_ arg0: Int) -> String { I18n.f("web.operation_failed_http", arg0) }
    public static func webOperationFailedHttp(_ arg0: Int64) -> String { I18n.f("web.operation_failed_http", arg0) }
    public static func webOperationFailedHttpItMay(_ arg0: String) -> String { I18n.f("web.operation_failed_http_it_may", arg0) }
    public static func webOperationFailedHttpItMay(_ arg0: Int) -> String { I18n.f("web.operation_failed_http_it_may", arg0) }
    public static func webOperationFailedHttpItMay(_ arg0: Int64) -> String { I18n.f("web.operation_failed_http_it_may", arg0) }
    public static var webPixivReturnedAnUnreadableResponse: String { I18n.t("web.pixiv_returned_an_unreadable_response") }
    public static var webReload: String { I18n.t("web.reload") }
    public static var webSettingsWereNotSyncedTo: String { I18n.t("web.settings_were_not_synced_to") }
    public static var webTooManyOperationsWaitA: String { I18n.t("web.too_many_operations_wait_a") }
    public static var webWebLoginExpired: String { I18n.t("web.web_login_expired") }
    public static var webWebLoginExpiredSignIn: String { I18n.t("web.web_login_expired_sign_in") }
    public static func webWebLoginIsForAnother(_ arg0: String) -> String { I18n.f("web.web_login_is_for_another", arg0) }
    public static func webWebLoginIsForAnother(_ arg0: Int) -> String { I18n.f("web.web_login_is_for_another", arg0) }
    public static func webWebLoginIsForAnother(_ arg0: Int64) -> String { I18n.f("web.web_login_is_for_another", arg0) }
    public static var webWebLoginNotEstablished: String { I18n.t("web.web_login_not_established") }
    public static var webWebLoginOk: String { I18n.t("web.web_login_ok") }
    public static func webWebRequestFailedHttp(_ arg0: String) -> String { I18n.f("web.web_request_failed_http", arg0) }
    public static func webWebRequestFailedHttp(_ arg0: Int) -> String { I18n.f("web.web_request_failed_http", arg0) }
    public static func webWebRequestFailedHttp(_ arg0: Int64) -> String { I18n.f("web.web_request_failed_http", arg0) }
    public static var webWorkNotFoundOrDeleted: String { I18n.t("web.work_not_found_or_deleted") }
    public static var webYouNeedToSignIn: String { I18n.t("web.you_need_to_sign_in") }

    // MARK: - 自定义格式化辅助

    /// 紧凑格式收藏数（`< 1000` 走精确复数模板，`>= 1000` 走 `AppFormat.compactCount` + `%@` 模板）。
    public static func commonBookmarksCompact(_ count: Int, language: ResolvedLanguage? = nil) -> String {
        let resolved = language ?? LanguageSettings.shared.safeResolved
        if abs(count) < 1000 {
            return I18n.formatCount("common.bookmarks", count: Int64(count), resolved: resolved)
        }
        return I18n.format("common.bookmarks_compact", args: [AppFormat.compactCount(count, language: resolved)], resolved: resolved)
    }

    /// 小说卡片紧凑格式收藏数（带前导 ` · `）。
    public static func novelBookmarksCompact(_ count: Int, language: ResolvedLanguage? = nil) -> String {
        let resolved = language ?? LanguageSettings.shared.safeResolved
        if abs(count) < 1000 {
            return I18n.formatCount("novel.bookmarks", count: Int64(count), resolved: resolved)
        }
        return I18n.format("novel.bookmarks_compact", args: [AppFormat.compactCount(count, language: resolved)], resolved: resolved)
    }
}
