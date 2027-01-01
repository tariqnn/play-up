/// Material plus PlayUp's own text, which follows the app language. Screens
/// import this instead of Material.
library;

export 'package:flutter/material.dart' hide Text;
export 'i18n.dart' show AppLang, Text, gameName, refreshWholeApp, tr;
