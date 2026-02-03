Add `final List<String> imageAssetAspectRatios;` to `CodeUpdateResult`.
Update constructor, `payloadProperties` (add `imageAssetAspectRatios` array), `fromJson`, `toJson`, and `filesToPersist` (add aspect_ratio to the json dump).

Update `_codeUpdateProperties()` method to include `ArrayPropery('imageAssetAspectRatios', itemsType: JsonPropertyType.string, maxItems: 999, itemsMaxLength: 20)` in the list of properties returned.

In `_handleImageGenerations`, iterate through `result.imageAssetAspectRatios` alongside names and prompts.
Implement a helper `_parseAspectRatio(String)` that maps 'portrait'->portrait, 'landscape'->landscape, else square.
Pass the `aspectRatio` to `ds.createImage(..., aspectRatio: aspectRatio)`.

Update `createImage` method signature to include `ImageGenerationAspectRatio aspectRatio = ImageGenerationAspectRatio.square` to match the `AiDataSource` abstract method definition.