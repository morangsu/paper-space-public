/// 首启引导门（附录 G）。
///
/// main 在 runApp 前按 app_settings.onboarding_done 设置；引导完成后置回 false，
/// go_router 的 redirect 据此把首启用户送到 /onboarding。
bool onboardingRequired = false;

/// 启动页偏好（v2 契约 §7.4）：main 读出 `app_settings.start_page` 后放到这里，
/// 路由在**第一次落地**时用它替换默认的 /overview，然后清空（只在启动时生效一次）。
String? bootStartLocation;
