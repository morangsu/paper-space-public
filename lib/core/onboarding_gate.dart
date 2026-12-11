/// 首启引导门（附录 G）。
///
/// main 在 runApp 前按 app_settings.onboarding_done 设置；引导完成后置回 false，
/// go_router 的 redirect 据此把首启用户送到 /onboarding。
bool onboardingRequired = false;