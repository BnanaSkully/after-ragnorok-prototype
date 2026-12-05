class_name Graphics
# Graphics quality and anti-aliasing for the 3D view (view only: no rules here).
# Chosen in Settings, remembered in user://settings.cfg ("graphics"), applied at once.
# High is the full look of the visual style pass; Medium and Low drop the costliest
# effects first, so a slower PC keeps a smooth camera. Numbers measured with
# tests/perf3d_bench.gd (performance pass, 5 Dec 2026).
#
#   High:   glow, ambient occlusion (SSAO) and bounced light (SSIL), 4096 shadow map, soft shadows
#   Medium: glow and SSAO; no SSIL (the costliest effect); 4096 shadow map, softer filter cheaper
#   Low:    no glow, SSAO or SSIL; 2048 shadow map, hard-edged shadows; the 3D scene drawn at
#           75% resolution and sharpened back up (AMD FSR 1), the HUD stays sharp

enum Quality { LOW, MEDIUM, HIGH }
const QUALITY_NAMES := ["Low", "Medium", "High"]
const QUALITY_KEYS := ["low", "medium", "high"]

# Anti-aliasing (smooth edges). One kind at a time: Nathan's project had MSAA, FXAA and
# TAA all on at once, which pays for three and blurs the picture. MSAA 2x is the default:
# clean edges on the tiles and models for a modest cost, and no smearing when the camera moves.
enum AA { OFF, FXAA, MSAA_2X, MSAA_4X, TAA }
const AA_NAMES := ["Off", "FXAA (fastest)", "MSAA 2x", "MSAA 4x", "TAA (soft)"]
const AA_KEYS := ["off", "fxaa", "msaa2", "msaa4", "taa"]

const SETTINGS_FILE := "user://settings.cfg"

static var quality: Quality = Quality.HIGH
static var aa: AA = AA.MSAA_2X

static func load_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_FILE)
	quality = maxi(0, QUALITY_KEYS.find(cfg.get_value("graphics", "quality", "high"))) as Quality
	aa = maxi(0, AA_KEYS.find(cfg.get_value("graphics", "aa", "msaa2"))) as AA

static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_FILE)
	cfg.set_value("graphics", "quality", QUALITY_KEYS[quality])
	cfg.set_value("graphics", "aa", AA_KEYS[aa])
	cfg.save(SETTINGS_FILE)

# Anti-aliasing and render scale go on the window's viewport (it draws the 3D view too).
static func apply_viewport(vp: Viewport) -> void:
	vp.msaa_3d = Viewport.MSAA_2X if aa == AA.MSAA_2X else (Viewport.MSAA_4X if aa == AA.MSAA_4X else Viewport.MSAA_DISABLED)
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == AA.FXAA else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = aa == AA.TAA
	if quality == Quality.LOW:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		vp.scaling_3d_scale = 0.75
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 1.0

# The effects that only exist in Forward+ (glow, SSAO, SSIL; see view_3d.setup_environment)
# and the sun's shadows.
static func apply_scene(env: Environment, sun: DirectionalLight3D) -> void:
	var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
	env.glow_enabled = forward_plus and quality >= Quality.MEDIUM
	env.ssao_enabled = forward_plus and quality >= Quality.MEDIUM
	env.ssil_enabled = forward_plus and quality == Quality.HIGH
	RenderingServer.directional_shadow_atlas_set_size(2048 if quality == Quality.LOW else 4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		[RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW][quality])
	sun.shadow_blur = [0.0, 1.0, 1.6][quality]
