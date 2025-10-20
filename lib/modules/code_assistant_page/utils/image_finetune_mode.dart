/// How the finetune should be done when starting from a reference image.
/// - createFromImage: generate a new image based on the image prompt and text prompt.
/// - updateImage: update the same image according to the prompt.
enum FinetuneMode {
  createFromImage,
  updateImage,
}
