shader_type canvas_item;

// Эффект старого ТВ поверх всего экрана (триггер чарта FX_OLD_TV, см.
// fx_controller.gd): лёгкое бочкообразное искривление, разделение цветных
// каналов (хроматическая аберрация), бегущие строки развёртки, шумок-помехи
// и виньетка по краям. Всё домножено на intensity — эффект плавно
// проявляется и растворяется, шейдер про время ничего не знает.
//
// fx_phase (0..1) — фаза помех/бегущей полосы, крутится и заворачивается
// на CPU в fx_controller.gd (см. тот же приём в background_beat_pulse.gd /
// xmb_wave_bg.gd): на слабых мобильных GPU фрагментный шейдер может тихо
// работать в mediump, где большое накопленное время рассыпает картинку.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float fx_phase : hint_range(0.0, 1.0) = 0.0;
uniform float scanline_count = 160.0;
uniform float aberration_px = 2.0;
uniform float noise_strength : hint_range(0.0, 1.0) = 0.18;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.4;

// Дешёвый псевдошум. Аргументы намеренно держатся небольшими (см. вызов
// ниже) — в mediump у fract() от больших чисел просто не хватает точности,
// и шум вырождается в полосы. Даже слегка деградировавший шум для СТАРОГО
// ТВ не страшен — это и так помехи, но совсем ломать картину не хочется.
float tv_noise(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 437.585453);
}

void fragment() {
	// Бочкообразное искривление: тянем UV от центра наружу тем сильнее,
	// чем дальше от центра — как выпуклое стекло кинескопа
	vec2 centered = SCREEN_UV - 0.5;
	vec2 uv = centered * (1.0 + dot(centered, centered) * 0.12 * intensity) + 0.5;

	// Хроматическая аберрация — красный и синий каналы разъезжаются
	// в стороны на пару экранных пикселей
	vec2 shift = vec2(aberration_px, 0.0) * SCREEN_PIXEL_SIZE * intensity;
	vec3 col = vec3(
		texture(screen_tex, uv + shift).r,
		texture(screen_tex, uv).g,
		texture(screen_tex, uv - shift).b
	);

	// Строки развёртки — тонкое затемнение каждой второй строки, медленно
	// ползёт вниз (фаза от CPU). Сдвиг фазы — ЦЕЛОЕ число периодов (10*TAU)
	// на цикл fx_phase, и он больше не умножается на scanline_count: раньше
	// сдвиг был fx_phase*0.06*scanline_count = 9.6 периода — нецелое, и на
	// каждом завороте fx_phase (раз в ~1.8 с) строки прыгали.
	float line = 0.5 + 0.5 * sin(uv.y * scanline_count * 6.2831853 + fx_phase * 62.831853);
	col *= 1.0 - line * 0.22 * intensity;

	// Бегущая широкая полоса, как на плохой вертикальной синхронизации
	float bar = smoothstep(0.0, 0.25, abs(fract(uv.y - fx_phase) - 0.5)) * 0.15 + 0.85;
	col *= mix(1.0, bar, intensity);

	// Помехи: сетка крупных "зёрен" + дрейф фазы ПО ОКРУЖНОСТИ (cos, sin) —
	// tv_noise не периодичен, линейный дрейф скакал бы на завороте fx_phase;
	// круговая траектория замыкается сама на себя (тот же loop_uv-приём, что
	// в node_2d.gdshader). Аргументы маленькие (см. tv_noise).
	float grain_ph = fx_phase * 6.2831853;
	float grain = tv_noise(floor(uv * 90.0) * 0.017 + vec2(cos(grain_ph), sin(grain_ph)) * 2.0);
	col += (grain - 0.5) * noise_strength * intensity;

	// Виньетка — затемнение к углам
	float vig = 1.0 - dot(centered, centered) * 2.0 * vignette_strength * intensity;
	col *= clamp(vig, 0.0, 1.0);

	COLOR = vec4(col, 1.0);
}
