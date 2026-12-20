import 'package:flutter_azure_tts/src/ssml/style_ssml.dart';
import 'package:flutter_azure_tts/src/voices/voices.dart';

String _escapeXmlText(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

class Ssml {
  const Ssml({
    required this.voice,
    required this.text,
    required this.speed,
    this.style,
    this.role,
  });

  final Voice voice;
  final String text;
  final double speed;
  final StyleSsml? style;
  final VoiceRole? role;

  @override
  String toString() => buildSsml;

  String get buildSsml {
    // 默认语速 1.0 不需要 <prosody>：Azure 只对 <speak>/<voice> 免计费，
    // 其余标签按字符计费；省略可省约 30 个计费字符/请求。
    // 卡片正文按纯文本传入，必须转义 XML 特殊字符，否则 A&B / <C> 会产生非法 SSML
    // 甚至被当作标签注入。
    final escapedText = _escapeXmlText(text);
    final content = speed == 1.0
        ? escapedText
        : "<prosody rate='$speed'>$escapedText<\/prosody>";
    return "<speak version='1.0' "
        "xmlns='http://www.w3.org/2001/10/synthesis' "
        "xml:lang='${voice.locale}'>"
        "<voice xml:lang='${voice.locale}' "
        "xml:gender='${voice.gender}' "
        "${style != null ? "xml:style='${style!.styleName}' " : ""}"
        "${role != null ? "xml:role='${role!.name}' " : ""}"
        "${style?.styleDegree != null ? "xml:styledegree='${style!.styleDegree}' " : ""}"
        "name='${voice.shortName}'>"
        "$content"
        "<\/voice><\/speak>";
  }
}
