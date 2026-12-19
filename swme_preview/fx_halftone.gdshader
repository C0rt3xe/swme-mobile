shader_type canvas_item;

// Halftone (триггер чарта FX_HALFTONE, см. fx_controller.gd) — комиксовый
// растр: поверх сцены проступает сетка тёмных точек, размер точки зависит
// от яркости под ней (тёмное = крупные точки). Сетка повёрнута на 45°,
// как в настоящей типографской печати.
//
// ВАЖНО: точки ЗАТЕМНЯЮТ саму сцену, а не заменяют её "бумагой с точками" —
// первая версия так делала, и геймплей становился нечитаемым: стрелки шире
// пары клеток растра просто растворялись в точечной каше. Теперь картинка
// остаётся сама собой (чуть высветленная, как бумага), растр — только
// печатная фактура поверх неё.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float cell_px : hint_range(4.0, 24.0) = 10.0;
// Насколько сильно точка затемняет сцену под собой: 1 = до черноты,
// меньше — мягче фактура и читаемее картинка
uniform float dot_strength : hint_range(0.0, 1.0) = 0.7;

void fragment() {
	// Экранные пиксели и та же система, повёрнутая на 45° (для сетки)
	vec2 sp = SCREEN_UV / SCREEN_PIXEL_SIZE;
	vec2 rp = vec2(sp.x + sp.y, sp.y - sp.x) * 0.70710678;

	// Центр клетки в повёрнутой системе -> обратно в экранные пиксели
	vec2 cell_center_r = (floor(rp / cell_px) + 0.5) * cell_px;
	vec2 cell_center = vec2(cell_center_r.x - cell_center_r.y, cell_center_r.x + cell_center_r.y) * 0.70710678;

	vec3 scr = texture(screen_tex, SCREEN_UV).rgb;
	vec3 cell_col = texture(screen_tex, cell_center * SCREEN_PIXEL_SIZE).rgb;
	float lum = dot(cell_col, vec3(0.299, 0.587, 0.114));

	// Тёмная клетка = крупная точка; 0.62 подобрано так, чтобы соседние
	// точки сливались только на совсем чёрных участках
	float radius = (1.0 - lum) * cell_px * 0.62;
	float dist = length(sp - cell_center);
	float dot_mask = smoothstep(radius, radius - 1.5, dist);

	// "Бумага" — сама сцена, слегка высветленная; "краска" — сцена,
	// затемнённая на dot_strength. Вся геометрия картинки сохраняется.
	vec3 paper = scr * 1.12 + vec3(0.05);
	vec3 inked = scr * (1.0 - dot_strength);
	vec3 halftone = mix(paper, inked, dot_mask);

	COLOR = vec4(mix(scr, halftone, intensity), 1.0);
}
