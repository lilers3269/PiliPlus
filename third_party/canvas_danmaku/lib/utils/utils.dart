import 'dart:math';
import 'dart:ui' as ui;

import 'package:canvas_danmaku/models/danmaku_content_item.dart';
import 'package:material_ui/material_ui.dart';

typedef DanmakuRecordResult = ({
  ui.Image image,
  double width,
  double height,
  bool hasPendingImages,
});

abstract final class DmUtils {
  static const maxRasterizeSize = 8192.0;

  static double devicePixelRatio = 1;
  static final Paint _selfSendPaint = Paint()
    ..style = PaintingStyle.stroke
    ..color = Colors.green;
  static final Paint _emojiPaint = Paint()..filterQuality = FilterQuality.medium;

  static void updateSelfSendPaint(double strokeWidth) {
    _selfSendPaint.strokeWidth = strokeWidth;
  }

  static String? fontFamily;

  static Size calcImageSize(
    DanmakuContentPart part,
    double fontSize,
  ) {
    final scale = part.scale.isFinite ? part.scale.clamp(0.5, 3.0) : 1.3;
    final ratio = part.aspectRatio.isFinite && part.aspectRatio > 0
        ? part.aspectRatio.clamp(0.4, 4.0)
        : 1.0;
    final height = fontSize * scale;
    return Size(height * ratio, height);
  }

  static DanmakuContentPart? singleImagePart(
    DanmakuContentItem content, {
    Set<String>? failedImageUrls,
  }) {
    if (content.count != null) return null;
    final parts = content.parts;
    if (parts == null || parts.length != 1) return null;
    final part = parts.first;
    if (!part.isImage) return null;
    final url = DanmakuContentItem.normalizeImageUrl(part.imageUrl!);
    if (failedImageUrls != null && failedImageUrls.contains(url)) {
      return null;
    }
    return part;
  }

  static void _appendParts({
    required ui.ParagraphBuilder builder,
    required DanmakuContentItem content,
    required double fontSize,
    required ui.TextStyle textStyle,
    Set<String>? failedImageUrls,
  }) {
    builder.pushStyle(textStyle);
    final parts = content.parts;
    if (parts == null || parts.isEmpty) {
      builder.addText(content.text);
      return;
    }
    for (final part in parts) {
      if (part.isText) {
        builder.addText(part.text!);
      } else if (part.isImage) {
        final normalizedUrl =
            DanmakuContentItem.normalizeImageUrl(part.imageUrl!);
        if (failedImageUrls != null &&
            failedImageUrls.contains(normalizedUrl)) {
          final fallback = part.fallbackText;
          if (fallback != null && fallback.isNotEmpty) {
            builder.addText(fallback);
          }
        } else {
          final size = calcImageSize(part, fontSize);
          builder.addPlaceholder(
            size.width,
            size.height,
            ui.PlaceholderAlignment.middle,
          );
        }
      }
    }
  }

  static void _drawImageContain(
    ui.Canvas canvas,
    ui.Image image,
    Rect dst,
  ) {
    final srcW = image.width.toDouble();
    final srcH = image.height.toDouble();
    if (srcW <= 0 || srcH <= 0 || dst.width <= 0 || dst.height <= 0) {
      return;
    }
    final scale = min(dst.width / srcW, dst.height / srcH);
    final renderW = srcW * scale;
    final renderH = srcH * scale;
    final left = dst.left + (dst.width - renderW) / 2;
    final top = dst.top + (dst.height - renderH) / 2;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, srcW, srcH),
      Rect.fromLTWH(left, top, renderW, renderH),
      _emojiPaint,
    );
  }

  static ui.Paragraph generateParagraph({
    required DanmakuContentItem content,
    required double fontSize,
    required int fontWeight,
    Set<String>? failedImageUrls,
  }) {
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
      textAlign: TextAlign.left,
      fontWeight: FontWeight.values[fontWeight],
      textDirection: TextDirection.ltr,
      fontFamily: fontFamily,
      maxLines: 1,
    ));

    if (content.count case final count?) {
      builder
        ..pushStyle(ui.TextStyle(
          color: content.color,
          fontSize: fontSize * 0.6,
        ))
        ..addText('($count)')
        ..pop();
    }

    _appendParts(
      builder: builder,
      content: content,
      fontSize: fontSize,
      textStyle: ui.TextStyle(color: content.color, fontSize: fontSize),
      failedImageUrls: failedImageUrls,
    );

    return builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
  }

  static ({double width, double height, double minTop}) measureParagraphBounds({
    required ui.Paragraph paragraph,
    required DanmakuContentItem content,
    required double strokeWidth,
  }) {
    double minTop = 0;
    double maxBottom = paragraph.height;
    double maxRight = paragraph.maxIntrinsicWidth;
    if (content.hasImages) {
      for (final box in paragraph.getBoxesForPlaceholders()) {
        if (box.top < minTop) minTop = box.top;
        if (box.bottom > maxBottom) maxBottom = box.bottom;
        if (box.right > maxRight) maxRight = box.right;
      }
    }
    final width =
        maxRight + strokeWidth + (content.selfSend ? 4.0 : 0.0);
    final height = (maxBottom - minTop) + strokeWidth;
    return (width: width, height: height, minTop: minTop);
  }

  static DanmakuRecordResult recordSingleImageDanmaku({
    required DanmakuContentPart part,
    required DanmakuContentItem content,
    required double fontSize,
    required double strokeWidth,
    Map<String, ui.Image>? emojiImages,
  }) {
    final size = calcImageSize(part, fontSize);
    final w = size.width + strokeWidth + (content.selfSend ? 4.0 : 0.0);
    final h = size.height + strokeWidth;
    final offset = Offset(
      (strokeWidth / 2.0) + (content.selfSend ? 2.0 : 0.0),
      strokeWidth / 2.0,
    );

    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    if (devicePixelRatio != 1) {
      canvas.scale(devicePixelRatio);
    }

    final url = DanmakuContentItem.normalizeImageUrl(part.imageUrl!);
    final emojiImage = emojiImages?[url];
    final hasPendingImages = emojiImage == null;
    if (emojiImage != null) {
      _drawImageContain(
        canvas,
        emojiImage,
        Rect.fromLTWH(offset.dx, offset.dy, size.width, size.height),
      );
    }

    if (content.selfSend) {
      canvas.drawRect(Rect.fromLTRB(0, 0, w, h), _selfSendPaint);
    }

    final pic = rec.endRecording();
    final img = pic.toImageSync(
      max(1, (w * devicePixelRatio).ceil()),
      max(1, (h * devicePixelRatio).ceil()),
    );
    pic.dispose();
    return (
      image: img,
      width: w,
      height: h,
      hasPendingImages: hasPendingImages,
    );
  }

  static DanmakuRecordResult recordDanmaku({
    required DanmakuContentItem content,
    required double fontSize,
    required int fontWeight,
    required double strokeWidth,
    Map<String, ui.Image>? emojiImages,
    Set<String>? failedImageUrls,
  }) {
    final single = singleImagePart(
      content,
      failedImageUrls: failedImageUrls,
    );
    if (single != null) {
      return recordSingleImageDanmaku(
        part: single,
        content: content,
        fontSize: fontSize,
        strokeWidth: strokeWidth,
        emojiImages: emojiImages,
      );
    }
    final paragraph = generateParagraph(
      content: content,
      fontSize: fontSize,
      fontWeight: fontWeight,
      failedImageUrls: failedImageUrls,
    );
    final result = recordDanmakuImageWithResult(
      contentParagraph: paragraph,
      content: content,
      fontSize: fontSize,
      fontWeight: fontWeight,
      strokeWidth: strokeWidth,
      emojiImages: emojiImages,
      failedImageUrls: failedImageUrls,
    );
    paragraph.dispose();
    return result;
  }

  static DanmakuRecordResult recordDanmakuImageWithResult({
    required ui.Paragraph contentParagraph,
    required DanmakuContentItem content,
    required double fontSize,
    required int fontWeight,
    required double strokeWidth,
    Map<String, ui.Image>? emojiImages,
    Set<String>? failedImageUrls,
  }) {
    final hasImages = content.hasImages;
    final boxes =
        hasImages ? contentParagraph.getBoxesForPlaceholders() : const <ui.TextBox>[];

    double minTop = 0;
    double maxBottom = contentParagraph.height;
    double maxRight = contentParagraph.maxIntrinsicWidth;
    for (final box in boxes) {
      if (box.top < minTop) minTop = box.top;
      if (box.bottom > maxBottom) maxBottom = box.bottom;
      if (box.right > maxRight) maxRight = box.right;
    }

    double w = maxRight + strokeWidth;
    final double h = (maxBottom - minTop) + strokeWidth;

    final offset = Offset(
      (strokeWidth / 2.0) + (content.selfSend ? 2.0 : 0.0),
      (strokeWidth / 2.0) - minTop,
    );

    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    if (devicePixelRatio != 1) {
      canvas.scale(devicePixelRatio);
    }

    if (strokeWidth != 0) {
      final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
        textAlign: TextAlign.left,
        fontWeight: FontWeight.values[fontWeight],
        textDirection: TextDirection.ltr,
        fontFamily: fontFamily,
        maxLines: 1,
      ));
      final Paint strokePaint = Paint()
        ..shader = content.isColorful
            ? const LinearGradient(
                    colors: [Color(0xFFF2509E), Color(0xFF308BCD)])
                .createShader(Rect.fromLTWH(0, 0, w, h))
            : null
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;

      if (!content.isColorful) {
        strokePaint.color = Colors.black;
      }

      if (content.count case final count?) {
        builder
          ..pushStyle(ui.TextStyle(
            fontSize: fontSize * 0.6,
            foreground: strokePaint,
          ))
          ..addText('($count)')
          ..pop();
      }

      _appendParts(
        builder: builder,
        content: content,
        fontSize: fontSize,
        textStyle: ui.TextStyle(fontSize: fontSize, foreground: strokePaint),
        failedImageUrls: failedImageUrls,
      );

      final strokeParagraph = builder.build()
        ..layout(const ui.ParagraphConstraints(width: double.infinity));

      canvas.drawParagraph(strokeParagraph, offset);
      strokeParagraph.dispose();
    }

    canvas.drawParagraph(contentParagraph, offset);

    bool hasPendingImages = false;
    if (hasImages && boxes.isNotEmpty) {
      final activeUrls = <String>[];
      for (final part in content.parts!) {
        if (part.isImage) {
          final normalizedUrl =
              DanmakuContentItem.normalizeImageUrl(part.imageUrl!);
          if (failedImageUrls == null ||
              !failedImageUrls.contains(normalizedUrl)) {
            activeUrls.add(normalizedUrl);
          }
        }
      }
      final count = min(activeUrls.length, boxes.length);
      for (var i = 0; i < count; i++) {
        final emojiImage = emojiImages?[activeUrls[i]];
        if (emojiImage == null) {
          hasPendingImages = true;
          continue;
        }
        final box = boxes[i];
        _drawImageContain(
          canvas,
          emojiImage,
          Rect.fromLTRB(
            offset.dx + box.left,
            offset.dy + box.top,
            offset.dx + box.right,
            offset.dy + box.bottom,
          ),
        );
      }
    }

    if (content.selfSend) {
      w += 4;
      canvas.drawRect(Rect.fromLTRB(0, 0, w, h), _selfSendPaint);
    }

    final pic = rec.endRecording();
    final img = pic.toImageSync(
      max(1, (w * devicePixelRatio).ceil()),
      max(1, (h * devicePixelRatio).ceil()),
    );
    pic.dispose();
    return (
      image: img,
      width: w,
      height: h,
      hasPendingImages: hasPendingImages,
    );
  }

  static ui.Image recordDanmakuImage({
    required ui.Paragraph contentParagraph,
    required DanmakuContentItem content,
    required double fontSize,
    required int fontWeight,
    required double strokeWidth,
    Map<String, ui.Image>? emojiImages,
    Set<String>? failedImageUrls,
  }) {
    return recordDanmakuImageWithResult(
      contentParagraph: contentParagraph,
      content: content,
      fontSize: fontSize,
      fontWeight: fontWeight,
      strokeWidth: strokeWidth,
      emojiImages: emojiImages,
      failedImageUrls: failedImageUrls,
    ).image;
  }

  static ui.Image recordSpecialDanmakuImg({
    required SpecialDanmakuContentItem content,
    required int fontWeight,
    required double strokeWidth,
  }) {
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
      textAlign: TextAlign.left,
      fontWeight: FontWeight.values[fontWeight],
      textDirection: TextDirection.ltr,
      fontSize: content.fontSize,
      fontFamily: fontFamily,
    ))
      ..pushStyle(ui.TextStyle(
        color: content.color,
        fontSize: content.fontSize,
        shadows: content.hasStroke
            ? [Shadow(color: Colors.black, blurRadius: strokeWidth)]
            : null,
      ))
      ..addText(content.text);

    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));

    final strokeOffset = strokeWidth / 2;
    final totalWidth = paragraph.maxIntrinsicWidth + strokeWidth;
    final totalHeight = paragraph.height + strokeWidth;

    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);

    Rect rect;

    if (content.rotateZ != 0 || content.matrix != null) {
      rect = _calculateRotatedBounds(
        totalWidth,
        totalHeight,
        content.rotateZ,
        content.matrix,
      );

      if (devicePixelRatio != 1) {
        canvas.scale(devicePixelRatio);
      }
      canvas.translate(strokeOffset - rect.left, strokeOffset - rect.top);

      if (content.matrix case final matrix?) {
        canvas.transform(matrix.storage);
      } else {
        canvas.rotate(content.rotateZ);
      }
      canvas.drawParagraph(paragraph, Offset.zero);
    } else {
      rect = Rect.fromLTRB(0, 0, totalWidth, totalHeight);

      if (devicePixelRatio != 1) {
        canvas.scale(devicePixelRatio);
      }
      canvas.drawParagraph(paragraph, Offset(strokeOffset, strokeOffset));
    }
    paragraph.dispose();

    double width = rect.width * devicePixelRatio;
    double height = rect.height * devicePixelRatio;
    if (width > maxRasterizeSize || height > maxRasterizeSize) {
      final scaledMaxSize = maxRasterizeSize / devicePixelRatio;
      final left = rect.left;
      final top = rect.top;
      double right = rect.right;
      double bottom = rect.bottom;

      if (width > maxRasterizeSize) {
        right = left + scaledMaxSize;
        width = maxRasterizeSize;
      }

      if (height > maxRasterizeSize) {
        bottom = top + scaledMaxSize;
        height = maxRasterizeSize;
      }

      rect = Rect.fromLTRB(left, top, right, bottom);
    }

    content.rect = rect;

    final pic = rec.endRecording();
    final img = pic.toImageSync(width.ceil(), height.ceil());
    pic.dispose();

    return img;
  }

  static Rect _calculateRotatedBounds(
    double w,
    double h,
    double rotateZ,
    Matrix4? matrix,
  ) {
    final double cosZ;
    final double cosY;
    final double sinZ;
    if (matrix == null) {
      cosZ = cos(rotateZ);
      sinZ = sin(rotateZ);
      cosY = 1;
    } else {
      cosZ = matrix[5];
      sinZ = matrix[1];
      cosY = matrix[10];
    }

    final wx = w * cosZ * cosY;
    final wy = w * sinZ;
    final hx = -h * sinZ * cosY;
    final hy = h * cosZ;

    final minX = _min4(0.0, wx, hx, wx + hx);
    final maxX = _max4(0.0, wx, hx, wx + hx);
    final minY = _min4(0.0, wy, hy, wy + hy);
    final maxY = _max4(0.0, wy, hy, wy + hy);

    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  @pragma("vm:prefer-inline")
  static double _min4(double a, double b, double c, double d) {
    final ab = a < b ? a : b;
    final cd = c < d ? c : d;
    return ab < cd ? ab : cd;
  }

  @pragma("vm:prefer-inline")
  static double _max4(double a, double b, double c, double d) {
    final ab = a > b ? a : b;
    final cd = c > d ? c : d;
    return ab > cd ? ab : cd;
  }
}
