import 'package:flutter/material.dart';
import 'design/design_gallery.dart';
import 'design/locl_theme.dart';

/// Vorschau des neuen Designsystems ohne Login und Backend.
/// `flutter run -t lib/main_gallery.dart`
void main() => runApp(MaterialApp(
      title: 'locl Designsystem',
      debugShowCheckedModeBanner: false,
      theme: LoclTheme.light(),
      home: const DesignGallery(),
    ));
