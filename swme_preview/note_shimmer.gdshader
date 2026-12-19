shader_type canvas_item;

// Диагональный блик по стрелкам (все 8 направлений + REVERSE/REVERSE_BACK) —
// та же идея, что и judgment_shimmer.gdshader ("ИДЕАЛЬНО!" и т.д.), но там
// был FRAGCOORD, потому что у Label каждый глиф — отдельный кусок атласа
// шрифта и обычный UV не даёт единой полосы через весь текст. У Sprite2D
// текстура одна цельная, UV уже единые на весь спрайт — блик идёт по
// ЛОКАЛЬНОМУ пространству стрелки, поэтому поворачивается вместе с ней
// (см. sprite.rotation_degrees в note.gd), а не остаётся диагональю экрана.
uniform float band_width : hint_range(0.02, 1.0) = 0.25;
uniform float shimmer_strength : hint_range(0.0, 3.0) = 1.2;
// Затемнение ШИРОКОЙ зоны вокруг белой полосы — блик читается контрастом,
// а не только добавкой белого. Без него на насыщенно-синей стрелке поверх
// синего фона блик был почти невидим: канал B уже на максимуме, а белесая
// полоса на синем контуре сливалась с фоном. Тёмная каёмка вокруг ядра
// даёт "глянец", заметный на ЛЮБОМ цвете контура.
uniform float shimmer_darken : hint_range(0.0, 1.0) = 0.35;
// До какой непрозрачности ядро полосы поднимает альфу. Тело стрелки — на
// 3/4 полупрозрачная заливка (альфа 0.3-0.6), и без этого белая полоса
// просвечивала фоном и тонула в нём — блик было видно только на тонком
// непрозрачном контуре. Поднимаем альфу ТОЛЬКО в ядре и только там, где
// стрелка вообще нарисована (см. presence) — за силуэт ничего не вылезает.
uniform float shine_opacity : hint_range(0.0, 1.0) = 0.95;

// Уже завёрнутая по модулю 1.0 фаза (см. note.gd, _shimmer_phase) — как и в
// judgment_shimmer.gdshader, тут заранее готовый fract() из скрипта, а не
// сырой растущий TIME, который на слабых мобильных GPU (mediump вместо
// highp во фрагментном шейдере) теряет точность.
uniform float shimmer_phase = 0.0;

void fragment() {
	vec4 tex_color = texture(TEXTURE, UV);

	float diag_pos = fract(UV.x + UV.y);
	float band = fract(diag_pos - shimmer_phase + 1.0);
	float dist = abs(band - 0.5);
	float shine = smoothstep(band_width, 0.0, dist) * shimmer_strength;
	// Широкая (вдвое шире ядра) зона затемнения; из неё вычтено само ядро,
	// чтобы тёмная каёмка обнимала белую полосу, а не глушила её.
	float sweep = smoothstep(band_width * 2.0, band_width * 0.5, dist);
	float darken = shimmer_darken * clamp(sweep - shine, 0.0, 1.0);

	// Ядро полосы: ЗАМЕНЯЕТ цвет чистым белым (а не прибавляет к нему — на
	// насыщенных красном/синем добавка почти не читалась) и поднимает альфу
	// к shine_opacity. presence гасит ядро на прозрачных пикселях вокруг
	// стрелки, чтобы белая полоса не висела в пустоте рядом с силуэтом.
	float presence = smoothstep(0.05, 0.3, tex_color.a);
	float core = clamp(shine, 0.0, 1.0) * presence;

	vec3 shimmered = mix(tex_color.rgb * (1.0 - darken), vec3(1.0), core);
	float alpha_out = mix(tex_color.a, max(tex_color.a, shine_opacity), core);
	COLOR = vec4(shimmered, alpha_out) * COLOR;
}
