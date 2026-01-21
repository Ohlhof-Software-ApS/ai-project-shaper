### OpenAI Vision & Image Edit Implementation Plan

I will implement the requested multi-modal capabilities for the OpenAI Data Source. This involves two distinct upgrades:

1.  **Vision for Text Generation**: Update the `OpenAiRequestPayload` base class (and all its subclasses) to accept `contextImages`. These images will be inserted into the `content` array of the user message using the `{ "type": "input_image", "image_url": ... }` structure, enabling Vision capabilities for all standard coding and planning tasks.

2.  **Image Editing Flow**: Implement the `EditImageRequestPayload` class targeting `https://api.openai.com/v1/images/edits`. This payload will mirror the existing `ImageRequestPayload` but add an `image` property containing the context images array. The `createImage` method in `OpenAiDataSource` will be updated to switch to this payload whenever context images are provided.

I will also update the `OpenAiDataSource` to handle the asynchronous loading of image file bytes into Base64 strings before constructing the payloads.