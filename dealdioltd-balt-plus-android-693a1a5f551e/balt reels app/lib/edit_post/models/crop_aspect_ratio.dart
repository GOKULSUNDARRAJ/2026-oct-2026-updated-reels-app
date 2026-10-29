import 'package:flutter/material.dart';

enum CropAspectRatioPreset {
  original,
  square,
  portrait,
  landscape;

  String get label {
    switch (this) {
      case CropAspectRatioPreset.original:
        return 'Original';
      case CropAspectRatioPreset.square:
        return '1:1';
      case CropAspectRatioPreset.portrait:
        return '4:5';
      case CropAspectRatioPreset.landscape:
        return '16:9';
    }
  }

  IconData get icon {
    switch (this) {
      case CropAspectRatioPreset.original:
        return Icons.crop_free_rounded;
      case CropAspectRatioPreset.square:
        return Icons.crop_square_rounded;
      case CropAspectRatioPreset.portrait:
        return Icons.crop_portrait_rounded;
      case CropAspectRatioPreset.landscape:
        return Icons.crop_16_9_rounded;
    }
  }

  double? get ratio {
    switch (this) {
      case CropAspectRatioPreset.original:
        return null;
      case CropAspectRatioPreset.square:
        return 1.0;
      case CropAspectRatioPreset.portrait:
        return 4.0 / 5.0;
      case CropAspectRatioPreset.landscape:
        return 16.0 / 9.0;
    }
  }
}
