extends RefCounted

## Shared helper to build SpriteFrames and AtlasTextures from grid sprite sheets.

static func load_texture_safe(path: String, fallback_w: int = 64, fallback_h: int = 96, fallback_color: Color = Color(0.55, 0.62, 0.78, 1.0)) -> Texture2D:
	if not path.is_empty() and ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is Texture2D:
			return res as Texture2D
	var img := Image.create(fallback_w, fallback_h, false, Image.FORMAT_RGBA8)
	img.fill(fallback_color)
	return ImageTexture.create_from_image(img)


static func build_frames_from_grid(
	tex_path: String,
	cols: int,
	rows: int,
	cell_w: int,
	cell_h: int,
	anim_defs: Dictionary,
	fallback_color: Color = Color(0.55, 0.62, 0.78, 1.0)
) -> SpriteFrames:
	var frames := SpriteFrames.new()
	if frames.has_animation("default"):
		frames.remove_animation("default")

	var tex := load_texture_safe(tex_path, cols * cell_w, rows * cell_h, fallback_color)
	var tex_w: int = int(tex.get_width())
	var tex_h: int = int(tex.get_height())
	var actual_w: int = maxi(1, tex_w / maxi(1, cols)) if tex_w >= cols else cell_w
	var actual_h: int = maxi(1, tex_h / maxi(1, rows)) if tex_h >= rows else cell_h
	var total_cells: int = maxi(1, cols * rows)

	for anim_name_var in anim_defs.keys():
		var anim_name: String = str(anim_name_var)
		var cfg: Dictionary = anim_defs[anim_name_var]
		var indices: Array = cfg.get("frames", [0])
		var fps: float = float(cfg.get("fps", 5.0))
		var loop: bool = bool(cfg.get("loop", true))

		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, fps)
		frames.set_animation_loop(anim_name, loop)

		for idx_var in indices:
			var idx: int = clampi(int(idx_var), 0, total_cells - 1)
			var col: int = idx % cols
			var row: int = idx / cols
			var atlas := AtlasTexture.new()
			atlas.atlas = tex
			atlas.region = Rect2(col * actual_w, row * actual_h, actual_w, actual_h)
			frames.add_frame(anim_name, atlas)

	return frames


static func extract_frame_atlas(tex_path: String, index: int, cols: int, cell_w: int, cell_h: int) -> Texture2D:
	var tex := load_texture_safe(tex_path, cols * cell_w, cell_h, Color(0.25, 0.28, 0.36, 1.0))
	var tex_w: int = int(tex.get_width())
	var tex_h: int = int(tex.get_height())
	var safe_cols: int = maxi(1, cols)
	var actual_w: int = maxi(1, tex_w / safe_cols)
	var actual_h: int = maxi(1, tex_h)
	var safe_rows: int = maxi(1, tex_h / maxi(1, actual_h))
	var clamped_idx: int = clampi(index, 0, safe_cols * safe_rows - 1)
	var col: int = clamped_idx % safe_cols
	var row: int = clamped_idx / safe_cols
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = Rect2(col * actual_w, row * actual_h, mini(actual_w, tex_w), mini(actual_h, tex_h))
	return atlas
