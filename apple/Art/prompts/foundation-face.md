# Foundation face (Hugging Face)

The base head every mask is designed on: lean, compact, high cheekbones, hollow
cheeks, a sharp jaw and a narrow chin, closed eyes and lips, no hair.
Result: `../reference/foundation-face.png`.

- Model: Z-Image Turbo (Tongyi-MAI, Apache 2.0), through the Hugging Face MCP
  (`mcp-tools/Z-Image-Turbo`)
- Settings: 896x1152 (7:9), 8 steps, shift 3, seed 11

## Prompt

Front view of one bald human head sculpted in smooth matte grey clay, a sculptor's anatomy reference model of a lean, gaunt adult. The camera looks straight at the face at eye level. The head is centered, perfectly symmetrical, and fully visible from the top of the skull down to a short neck, with empty space around it. Plain dark navy blue background.

Face and head shape: slim and compact, not long. Rounded skull dome and smooth forehead. Very prominent high cheekbones. Deeply sunken, hollow cheeks: below each cheekbone the surface curves inward, leaving a clear dark hollow between the cheekbone and the jaw. A sharp, chiseled, angular jawline with visible jaw corners below the ears, running in straight lines down to a small, narrow, firm chin. A straight slender nose. Small ears pressed flat against the sides of the head. Realistic adult proportions: the eyes sit halfway down the head.

Expression: calm and neutral, eyes gently closed with smooth eyelids, thin lips closed and relaxed.

Surface: hairless, no eyebrows, no pores, no wrinkles, uniform matte grey clay with no color, no paint, no makeup, no jewelry.

Lighting: a strong key light from the upper left, very faint fill light, thin cool rim light along the right edge. Deep soft shadows fill the hollow cheeks and sit under the jawline, so the bone structure reads clearly.

Style: clean high-detail 3D render, sharp focus, studio shot, no text, no watermark, no border.

## Notes

- Name the bone structure in plain anatomy words ("sunken cheeks", "visible jaw
  corners", "narrow chin") and say what the light should reveal. The first try
  (seed 7, softer wording) came back with full cheeks and a soft jaw.
- One subject, one view, plain background, "no text, no watermark": fewer errors.
- The ears still come out large; a mask covers them.
