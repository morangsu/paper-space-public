/// 全部界面文案集中在此（V1 单语：中文）。
/// 不引 ARB/gen-l10n：Material 组件的中文由 flutter_localizations 承担，
/// 业务文案走这个常量类，改文案只动一处。
abstract final class AppStrings {
  static const appName = '纸间';
  static const appTagline = '把今天的记忆，留到明天';

  // 导航
  static const navOverview = '总览';
  static const navAi = 'AI';
  static const navReview = '复习';
  static const navLibrary = '卡库';
  static const navEditor = '新建卡片';
  static const navSettings = '设置';

  // 复习
  static const reviewTitle = '复习';
  static const showAnswer = '显示答案';
  static const stopReview = '停止复习';
  static const sessionDone = '今日队列已清空';
  static const sessionDoneHint = '休息一下，或者换个科目继续。';
  static const again = '重来';
  static const hard = '困难';
  static const good = '良好';
  static const easy = '简单';
  static const gradeHint = '这次想起来有多费劲？';

  // 卡库 / 编辑器
  static const libraryTitle = '卡库';
  static const searchHint = '搜索题目或答案';
  static const newCard = '新建卡片';
  static const frontLabel = '正面（问题）';
  static const backLabel = '背面（答案）';
  static const cardTypeLabel = '卡片类型';
  static const clozeLabel = '填空文本';
  static const statsTitle = '统计';
  static const statsAllDecks = '全部科目';
  static const statsStreak = '连续复习';
  static const statsToday = '今天';
  static const historyTitle = '复习历史';
  static const tagsTitle = '标签';
  static const tagsEmpty = '还没有标签';
  static const historyEmpty = '还没有复习记录';
  static const saveCard = '保存卡片';
  static const cardSaved = '卡片已保存';
  static const emptyLibrary = '还没有卡片';
  static const emptyLibraryHint = '新建一张，或从 Anki / CSV 导入。';

  // 科目 / 卡组
  static const decksTitle = '科目管理';
  static const deckDetail = '科目详情';
  static const deckSettings = '学习参数';
  static const importAction = '导入';
  static const newDeck = '新建科目';
  static const deckName = '科目名';
  static const switchSubject = '切换科目';

  // 导入
  static const importTitle = '导入卡片';
  static const importPickFile = '选择 .apkg 或 .csv 文件';
  static const importParsing = '正在解析…';
  static const importPreview = '导入预览';
  static const importConfirm = '确认导入';
  static const importReport = '导入结果';
  static const importSuccess = '成功';
  static const importSkipped = '跳过';
  static const importFailed = '失败';

  // 设置
  static const settingsTitle = '设置';
  static const scheduler = '学习参数';
  static const appearance = '外观';
  static const a11y = '辅助功能';
  static const data = '数据与隐私';
  static const about = '关于';
  static const themeLight = '浅色';
  static const themeDark = '深色';
  static const themeSystem = '跟随系统';
  static const reducedMotion = '减少动效';
  static const fontScale = '字号缩放';
  /// v3.1.1：本地导出是 zip 备份包（.paperbak），不再叫 JSON。
  static const exportBackup = '导出备份包';
  static const restoreBackup = '从备份包恢复';
  static const restorePending = '恢复功能将在 M1b 提供';
  static const clearSample = '清除示例数据';
  static const retention = '目标记忆率';
  static const newPerDay = '每日新卡上限';
  static const reviewPerDay = '每日复习上限';

  // 同步（/sync，附录 I）
  static const syncTitle = '同步';
  static const syncSubtitle = '两台设备，一个同步文件，口令加密';

  // 故障态（/error，附录 H）
  static const errorTitle = '出错了';
  static const errorSubtitle = '出问题的是这次操作，不是你的数据';
  static const errorNoDetail = '这里没有更具体的错误信息。';
  static const errorDiagnosticsHint = '只记录异常类型与摘要，不含卡片或笔记正文；可安全粘贴给开发者。';
  static const errorCopy = '复制诊断信息';
  static const errorCopied = '诊断信息已复制（不含卡片内容）';
  static const errorRecent = '最近错误';
  static const errorClear = '清空';
  static const errorBackReview = '回到复习';
  static const errorBackPrev = '返回上一页';

  // 通用
  static const cancel = '取消';
  static const confirm = '确认';
  static const save = '保存';
  static const close = '关闭';
  static const retry = '重试';
  static const empty = '暂无内容';
  static const loading = '加载中…';
}
