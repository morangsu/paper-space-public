# 安全策略与漏洞报告

## 支持的版本

只维护最新正式发布版本（见 [GitHub Releases](https://github.com/morangsu/paper-space-public/releases/latest)）。旧版本与 `pending` 开发分支不提供安全回补；如问题影响已发布版本，会在下个正式版本修复并在 `CHANGELOG.md` 说明。

## 报告漏洞

请使用 GitHub 的私密漏洞报告：<https://github.com/morangsu/paper-space-public/security/advisories/new>（仓库 **Security → Advisories → Report a vulnerability**）。

请勿在公开 Issue、PR、Discussion 或聊天中披露以下内容：

- 真实口令、Token、API Key、同步密钥、签名材料或设备序列号；
- 用户数据库、备份包、同步包、含个人内容的截图或日志；
- 尚未修复漏洞的可直接利用细节。

报告建议包含：受影响版本与构建号（`versionName+versionCode`）、Android 版本与设备型号（不要提供序列号）、复现步骤、影响评估、最小化且脱敏的验证材料。如凭据可能已泄露，请先自行轮换，再提交报告。

## 范围

在范围内：

- Android 应用本体：本地数据、导入/导出与备份、同步与加密、练习模块、TTS/OCR/AI 等功能的客户端安全；
- 本仓库的构建、签名、CI/CD、发布自动化与 GitHub 仓库配置安全问题；
- 文档中会误导用户泄露凭据或降低安全性的错误。

不在范围内：第三方服务（GitHub、Gitee、WebDAV 服务商、Azure、模型下载源等）自身漏洞；用户自行配置的端点、系统权限与环境；社会工程、物理访问、Root/越狱设备上的本地攻击；无实际影响的纯理论问题。

## 处理方式

- 这是个人维护项目，无漏洞赏金；会按尽力原则处理，通常 7 天内确认收到，确认后评估影响与修复计划。
- 修复发布前请保持私密沟通；修复后可在 `CHANGELOG.md` 与安全公告中致谢（如愿意）。
- 善意研究请仅使用自己的数据与账号，不要访问他人数据、不要进行拒绝服务或破坏性测试，并给予合理的修复时间。

## 凭据与仓库红线

- 签名 keystore、口令与 Android 签名 Secrets 只存在于仓库外本地目录或 GitHub 加密 Secrets，不进入版本库、日志、Issue 或 Release 附件。
- Release 资产只包含 APK、`.sha256` 与校验清单（`release-manifest.json`），不包含构建环境、密钥或用户数据。
