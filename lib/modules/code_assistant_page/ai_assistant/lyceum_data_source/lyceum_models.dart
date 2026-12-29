/// Model registry and identifiers for Lyceum Technology serverless inference.
class LyceumModels {
  LyceumModels._();

  static const String deepseekV4Pro = 'deepseek/deepseek-v4-pro';
  static const String deepseekV4Flash = 'deepseek/deepseek-v4-flash-0731';
  static const String kimiK27Code = 'moonshotai/kimi-k2.7-code';
  static const String kimiK31Pro = 'moonshotai/kimi-k3.1-pro';
  static const String kimiK26 = 'moonshotai/kimi-k2.6';
  static const String glm53 = 'z-ai/glm-5.3';
  static const String glm53Flash = 'z-ai/glm-5.3-flash';
  static const String qwen35_397b = 'qwen/qwen3.5-397b-a17b';
  static const String minimaxM3 = 'minimax/minimax-m3';

  static const String defaultModel = deepseekV4Pro;

  static const List<String> all = [
    // deepseekV4Pro,
    deepseekV4Flash,
    // kimiK27Code,
    kimiK31Pro,
    // kimiK26,
    glm53,
    glm53Flash,
    qwen35_397b,
    // minimaxM3,
  ];

  static String label(String modelId) {
    switch (modelId) {
      case deepseekV4Pro:
        return 'DeepSeek V4 Pro (1M context)';
      case deepseekV4Flash:
        return 'DeepSeek V4 Flash 0731 (Fast / Low-cost)';
      case kimiK27Code:
        return 'Kimi K2.7 Code (256K context)';
      case kimiK31Pro:
        return 'Kimi K3.1 Pro';
      case kimiK26:
        return 'Kimi K2.6 (Multimodal · 256K)';
      case glm53:
        return 'GLM-5.3 (1M context)';
      case glm53Flash:
        return 'GLM-5.3 Flash (Fast)';
      case qwen35_397b:
        return 'Qwen 3.5 397B MoE';
      case minimaxM3:
        return 'MiniMax M3 (1M context)';
      default:
        return modelId;
    }
  }
}
