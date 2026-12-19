shader_type canvas_item;

// Волна/дисторшн (триггер чарта FX_WAVE, см. fx_controller.gd) — картинка
// плывёт синусоидой, как под водой или во сне. Для спокойных и
// психоделических секций; красиво в паре с плавным перетоком цвета фона.
//
// fx_phase (0..1) крутится на CPU в fx_controller.gd — тот же приём
// mediump-безопасности, что и у остальных анимированных шейдеров проекта.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float fx_phase : hint_range(0.0, 1.0) = 0.0;
uniform float amplitude_px = 12.0;
uniform float frequency = 9.0; // сколько волн укладывается по высоте экрана

void fragment() {
	float ph = fx_phase * 6.2831853;
	vec2 uv = SCREEN_UV;
	// Две перпендикулярные волны с разными частотами — движение выглядит
	// "жидким", а не как жёсткая гармошка в одну сторону. ВАЖНО: фаза входит
	// в sin/cos только с ЦЕЛЫМ множителем (тут — 1 и 2): fx_phase
	// заворачивается на CPU по 1.0, и только целые гармоники ph = fx_phase*TAU
	// продолжаются через заворот без шва. Раньше стояло ph*1.3 — картинку
	// дёргало на каждом цикле (раз в 1/phase_speed секунд), как плохо
	// склеенное видео.
	uv.x += sin(uv.y * frequency + ph) * amplitude_px * SCREEN_PIXEL_SIZE.x * intensity;
	uv.y += cos(uv.x * frequency * 0.8 + ph * 2.0) * amplitude_px * 0.6 * SCREEN_PIXEL_SIZE.y * intensity;
	COLOR = vec4(texture(screen_tex, uv).rgb, 1.0);
}
