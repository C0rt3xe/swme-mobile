shader_type canvas_item;

// Глитч "битого видеофайла" (триггер чарта FX_GLITCH, см. fx_controller.gd):
// экран нарезан на горизонтальные полосы, случайные полосы дёргаются вбок,
// цветные каналы разъезжаются. Чем выше intensity, тем больше полос
// срабатывает одновременно и тем дальше они уезжают.
//
// fx_phase (0..1) крутится на CPU в fx_controller.gd (mediump-безопасность,
// см. комментарий в fx_old_tv.gdshader). За один оборот фазы глитч меняет
// картинку GLITCH_FPS раз — рваный "степовый" ритм дёрганий, как у настоящего
// битого декодера, а не плавное елозение.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float fx_phase : hint_range(0.0, 1.0) = 0.0;
uniform float band_count = 24.0;
uniform float max_shift_px = 46.0;
uniform float aberration_px = 3.0;

const float GLITCH_FPS = 16.0;

// Аргументы держим маленькими (см. вызов) — fract() от больших чисел в
// mediump теряет точность; деградация тут не критична (это и так помехи),
// но осознанно не раздуваем
float glitch_hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 437.585453);
}

void fragment() {
	float band = floor(SCREEN_UV.y * band_count);
	float frame = floor(fx_phase * GLITCH_FPS);
	float rnd = glitch_hash(vec2(band * 0.131, frame * 0.719));

	// Полоса "сработала", если её случайное число попало в верхний хвост —
	// ширина хвоста растёт с intensity (на пике дёргается ~треть полос)
	float active = step(1.0 - 0.35 * intensity, rnd);
	float shift = (rnd - 0.5) * 2.0 * active * max_shift_px * SCREEN_PIXEL_SIZE.x * intensity;

	vec2 uv = vec2(SCREEN_UV.x + shift, SCREEN_UV.y);

	// Разъезд каналов: лёгкий постоянный + сильный на сработавших полосах
	vec2 ab = vec2(aberration_px, 0.0) * SCREEN_PIXEL_SIZE * intensity * (0.4 + active);
	COLOR = vec4(
		texture(screen_tex, uv + ab).r,
		texture(screen_tex, uv).g,
		texture(screen_tex, uv - ab).b,
		1.0
	);
}
