abstract class LocalApiPayload {
  Map<String, dynamic> toJson();
}

class RemoteContextImage {
  final String? base64;
  final String? macFilePath;
  final String? mimeType;
  String? description;

  RemoteContextImage({this.base64, this.macFilePath, this.mimeType, this.description});

  Map<String, dynamic> toJson() {
    return {
      if (base64 != null) 'base64': base64,
      if (macFilePath != null) 'macFilePath': macFilePath,
      if (mimeType != null) 'mimeType': mimeType,
      if (description != null) 'description': description,
    };
  }
}

class LocalApiGenericPayload implements LocalApiPayload {
  final String prompt;
  final bool? attachCode;
  final List<String>? scopeFolderPaths;
  final bool? useGoogleSearch;
  final List<RemoteContextImage>? contextImages;
  final String? conversationId;

  LocalApiGenericPayload({
    required this.prompt,
    this.attachCode,
    this.scopeFolderPaths,
    this.useGoogleSearch,
    this.contextImages,
    this.conversationId,
  });

  @override
  Map<String, dynamic> toJson() {
    return {
      'prompt': prompt,
      if (attachCode != null) 'attachCode': attachCode,
      if (scopeFolderPaths != null) 'scopeFolderPaths': scopeFolderPaths,
      if (useGoogleSearch != null) 'useGoogleSearch': useGoogleSearch,
      if (contextImages != null) 'contextImages': contextImages!.map((i) => i.toJson()).toList(),
      if (conversationId != null) 'conversationId': conversationId,
    };
  }
}

class LocalApiPlanPayload implements LocalApiPayload {
  final String? flowName;
  final String prompt;
  final List<String>? scopeFolderPaths;
  final List<RemoteContextImage>? contextImages;
  final bool? alwaysAutoRun;
  final bool? visualReviewEnabled;

  LocalApiPlanPayload({
    this.flowName,
    required this.prompt,
    this.scopeFolderPaths,
    this.contextImages,
    this.alwaysAutoRun,
    this.visualReviewEnabled,
  });

  @override
  Map<String, dynamic> toJson() {
    return {
      if (flowName != null) 'flowName': flowName,
      'prompt': prompt,
      if (scopeFolderPaths != null) 'scopeFolderPaths': scopeFolderPaths,
      if (contextImages != null) 'contextImages': contextImages!.map((i) => i.toJson()).toList(),
      if (alwaysAutoRun != null) 'alwaysAutoRun': alwaysAutoRun,
      if (visualReviewEnabled != null) 'visualReviewEnabled': visualReviewEnabled,
    };
  }
}

class LocalApiArtworkPayload implements LocalApiPayload {
  final String prompt;
  final List<RemoteContextImage>? contextImages;
  final String? aspectRatio;
  final String? resolution;
  final int? imagesPerScene;
  final int? numberOfScenes;

  LocalApiArtworkPayload({
    required this.prompt,
    this.contextImages,
    this.aspectRatio,
    this.resolution,
    this.imagesPerScene,
    this.numberOfScenes,
  });

  @override
  Map<String, dynamic> toJson() {
    return {
      'prompt': prompt,
      if (contextImages != null) 'contextImages': contextImages!.map((i) => i.toJson()).toList(),
      if (aspectRatio != null) 'aspectRatio': aspectRatio,
      if (resolution != null) 'resolution': resolution,
      if (imagesPerScene != null) 'imagesPerScene': imagesPerScene,
      if (numberOfScenes != null) 'numberOfScenes': numberOfScenes,
    };
  }
}

class LocalApiSavePlanPayload implements LocalApiPayload {
  final String targetPath;
  final String prompt;

  LocalApiSavePlanPayload({
    required this.targetPath,
    required this.prompt,
  });

  @override
  Map<String, dynamic> toJson() {
    return {
      'targetPath': targetPath,
      'prompt': prompt,
    };
  }
}

class RemoteJob {
  final String id;
  final String type;
  final String status;
  final String prompt;

  RemoteJob({
    required this.id,
    required this.type,
    required this.status,
    required this.prompt,
  });

  factory RemoteJob.fromJson(Map<String, dynamic> json) {
    return RemoteJob(
      id: (json['id'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      prompt: (json['prompt'] ?? '').toString(),
    );
  }
}
//TODO Remove `scopeFolderPaths` fields from local API payload models for generic and plan workflows. Add any payload classes needed for remote config list/select/create endpoints if those endpoints are implemented. Keep `alwaysAutoRun` and other unrelated workflow options. Do not serialize old `scopeFolderPath` or `scopeFolderPaths` keys anymore.
