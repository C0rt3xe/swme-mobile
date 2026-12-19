shader_type canvas_item;

uniform vec2 tilt = vec2(0.0, 0.0);
uniform float strength : hint_range(0.0, 1.0) = 0.3;
uniform float sheen_strength : hint_range(0.0, 1.0) = 0.25;

// Цвет узла (modulate * self_modulate) — фрагмент ниже собирает COLOR с нуля
// из текстуры, поэтому сам по себе он тонировку узла терял бы. Забираем её
// в вершинном шаге и домножаем в конце: так рамка красится цветом
// интерфейса (см. ui_tint_service.gd) наравне с обычными спрайтами.
varying vec4 node_tint;

void vertex() {
	node_tint = COLOR;
}

void fragment() {
	vec2 centered = UV - 0.5;

	// ПОМЕНЯЛИ МИНУС НА ПЛЮС: теперь карта наклоняется ровно в обратную сторону!
	float z = 1.0 + dot(centered, tilt) * strength;

	vec2 proj_uv = (centered / z) + 0.5;

	if (proj_uv.x < 0.0 || proj_uv.x > 1.0 || proj_uv.y < 0.0 || proj_uv.y > 1.0) {
		COLOR = vec4(0.0);
	} else {
		vec4 tex_color = texture(TEXTURE, proj_uv);

		// Блик тоже развернули (поменяли + на -), чтобы он реалистично скользил
		vec2 highlight_pos = vec2(0.5) - tilt * 0.35;
		float dist = distance(proj_uv, highlight_pos);
		float highlight = smoothstep(0.55, 0.0, dist) * sheen_strength * tex_color.a;

		COLOR = (tex_color + vec4(highlight, highlight, highlight, 0.0)) * node_tint;
	}
}
