shader_type canvas_item;

// Постеризация (триггер чарта FX_POSTERIZE, см. fx_controller.gd) — грубое
// квантование цветов: плавные градиенты превращаются в плоские заливки с
// резкими ступенями, как на старых консолях или трафаретных постерах.
// В паре с FX_PIXELATE даёт честный "геймбой"-режим.
//
// Появление анимируется через ГЛУБИНУ квантования: intensity ведёт число
// уровней от 48 (неотличимо от оригинала) к min_levels — ступени
// проступают постепенно, а не хлопком.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float min_levels : hint_range(2.0, 16.0) = 5.0;

void fragment() {
	vec3 scr = texture(screen_tex, SCREEN_UV).rgb;
	float levels = mix(48.0, min_levels, intensity);
	vec3 quantized = floor(scr * levels + 0.5) / levels;
	// Сам квантайзер подмешиваем быстро (к intensity 0.35 он уже полный) —
	// дальше "жёсткость" растёт только за счёт падения levels
	COLOR = vec4(mix(scr, quantized, min(intensity * 3.0, 1.0)), 1.0);
}
