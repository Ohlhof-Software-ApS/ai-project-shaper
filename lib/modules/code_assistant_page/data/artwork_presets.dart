import '../models/image_context_settings.dart';

// Curated presets for quick artwork context selection.
const List<ImageContextSettings> kArtworkPresets = [
  ImageContextSettings(
    id: 'none',
    name: 'No specific style',
    description: 'Use only the text you provide. No additional style constraints.',
  ),
  ImageContextSettings(
    id: 'hd_cel_shaded_somber_fantasy',
    name: 'HD cel‑shaded somber fantasy',
    description:
        'Hand‑painted look with painterly cel‑shade and a somber mood. Readable silhouettes, muted palette. Inspired by Zelda: Breath of the Wild and Hollow Knight for look and feel.',
    style: 'HD cel‑shaded × hand‑painted; painterly brush texture; crisp silhouettes; clean ink‑like edges',
    palette: 'muted, desaturated colors; soft sky blues; moss greens; tarnished gold; inky blacks',
    mood: 'somber; melancholic; adventurous‑yet‑quiet',
    composition: 'character‑first portrait or scene; clear negative space; layered depth; rule of thirds',
    lighting: 'bright key + soft fill, warm rim; shallow DOF; gentle bloom; lifted midtones',
    camera: '35–50mm perspective; slight low‑angle for hero shots; cinematic crop',
    texture: 'painterly brushes; subtle paper/canvas grain',
    quality: 'high resolution; clean edges; readable forms',
    negative: 'avoid neon saturation; avoid photoreal plastic skin; no borders; no copyrighted characters',
  ),
];
