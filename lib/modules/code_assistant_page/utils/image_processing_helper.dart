import 'dart:typed_data';
import 'package:image/image.dart' as img;

class ImageProcessingHelper {
  ImageProcessingHelper._();

  /// Removes the solid background color detected at (0,0) from the image bytes.
  /// Returns a PNG with transparency.
  static Uint8List removeSolidBackground(Uint8List imageBytes) {
    final decodedImage = img.decodeImage(imageBytes);
    if (decodedImage == null) return imageBytes;

    if (decodedImage.width == 0 || decodedImage.height == 0) return imageBytes;

    // 1. Sample background color at (0,0)
    final bgPixel = decodedImage.getPixel(0, 0);
    final bgR = bgPixel.r;
    final bgG = bgPixel.g;
    final bgB = bgPixel.b;

    // 2. Define tolerance to catch compression artifacts
    const int tolerance = 35;

    // 3. Iterate and process
    for (var y = 0; y < decodedImage.height; y++) {
      for (var x = 0; x < decodedImage.width; x++) {
        final pixel = decodedImage.getPixel(x, y);

        final rDist = (pixel.r - bgR).abs();
        final gDist = (pixel.g - bgG).abs();
        final bDist = (pixel.b - bgB).abs();

        if (rDist < tolerance && gDist < tolerance && bDist < tolerance) {
          // Set alpha to 0 (transparent)
          // In package:image v4, modifying properties on the pixel iterator updates the image.
          pixel.a = 0;
        }
      }
    }

    // 4. Encode to PNG to preserve transparency
    return Uint8List.fromList(img.encodePng(decodedImage));
  }
}
//TODO In `ImageProcessingHelper.removeSolidBackground`, before processing pixels, check `decodedImage.numChannels`. If the image has fewer than 4 channels (e.g. RGB), convert it to a 4-channel (RGBA) image (e.g. using `decodedImage.convert(numChannels: 4)` or equivalent `package:image` functionality). This ensures that setting `pixel.a = 0` effectively creates transparency in the output PNG.
