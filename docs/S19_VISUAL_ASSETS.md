# S19 visual asset notes

The decorative heart illustration is saved at `docs/figures/s19_heart_atlas.png`
(1122 x 1402 pixels, RGBA with transparent alpha). It was generated with the
built-in imagegen tool, then copied into this repository without editing the
generated bitmap. It is a visual accent, not a labeled anatomical reference.

The dashboard renders it at low opacity behind the interface and in the header
and BPM card. Plotting areas stay opaque. The Heart art button hides these image
layers; missing artwork does not affect streaming, measurements or exports.
The rest of the interface, gradient, charts and controls are drawn in Python.

Final generation prompt:

> Use case: stylized-concept. Asset type: decorative background artwork for a polished dark navy ECG engineering dashboard, not a medical diagram. Primary request: a beautifully rendered sculptural anatomical human heart, isolated on a genuinely transparent background. Style: premium scientific 3D illustration, refined translucent smoky glass and delicate mint-teal luminous contour lines with a very restrained warm coral light in its core. Recognizable anatomical-heart silhouette with major vessels, tasteful and non-graphic, no flesh or blood. Three-quarter front view, complete heart and vessels in frame, subject centered with modest transparent padding. Crisp sculptural detail and subtle fine mesh lines; elegant cinematic lighting suitable for use at low opacity behind a dark UI. One heart only. No pedestal, no ground plane, no surrounding objects, no text, labels, symbols, axes, waveforms, logo, watermark, interface panels, or checkerboard. Preserve a truly transparent alpha channel.
