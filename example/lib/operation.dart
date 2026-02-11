enum Operation {
  resize,
  resizeToFit,
  crop,
  rotate90,
  flipHorizontal,
  grayscale,
  invert,
  blur,
  brightness,
  contrast,
  saturation,
  hue,
  resizeAndGrayscale,
}

extension OperationExtension on Operation {
  String get displayName {
    switch (this) {
      case Operation.resize:
        return 'Resize (800x600)';
      case Operation.resizeToFit:
        return 'Resize to Fit (800x600)';
      case Operation.crop:
        return 'Crop (center 50%)';
      case Operation.rotate90:
        return 'Rotate 90°';
      case Operation.flipHorizontal:
        return 'Flip Horizontal';
      case Operation.grayscale:
        return 'Grayscale';
      case Operation.invert:
        return 'Invert';
      case Operation.blur:
        return 'Blur (sigma=3.0)';
      case Operation.brightness:
        return 'Brightness +30';
      case Operation.contrast:
        return 'Contrast +30';
      case Operation.saturation:
        return 'Saturation +30';
      case Operation.hue:
        return 'Hue +180°';
      case Operation.resizeAndGrayscale:
        return 'Resize + Grayscale';
    }
  }

  // Parameter values – adapt to each plugin's API
  Map<String, dynamic> get params {
    switch (this) {
      case Operation.resize:
        return {'width': 800, 'height': 600};
      case Operation.resizeToFit:
        return {'maxWidth': 800, 'maxHeight': 600};
      case Operation.crop:
        return {'ratio': 0.5}; // crop center 50%
      case Operation.rotate90:
        return {'degrees': 90};
      case Operation.flipHorizontal:
        return {};
      case Operation.grayscale:
        return {};
      case Operation.invert:
        return {};
      case Operation.blur:
        return {'sigma': 3.0};
      case Operation.brightness:
        return {'value': 30};
      case Operation.contrast:
        return {'value': 30};
      case Operation.saturation:
        return {'value': 30};
      case Operation.hue:
        return {'value': 180};
      case Operation.resizeAndGrayscale:
        return {'width': 600, 'height': 600};
    }
  }
}