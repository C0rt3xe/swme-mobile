shader_type canvas_item;

// Блеск, бегущий по диагонали через надпись ("ИДЕАЛЬНО!" и т.д.) —
// независимо от UV отдельных глифов шрифта. У Label каждый символ — это
// свой маленький кусочек атласа шрифта, поэтому обычный UV не даёт единой
// полосы через весь текст; вместо этого берём экранные координаты
// фрагмента (FRAGCOORD), которые едины для всей надписи сразу.
//
// Базовый цвет ("своим цветом") остаётся как есть — его выставляет
// _judgment_label.modulate в chart_manager.gd под конкретный уровень
// попадания (ИДЕАЛЬНО/ОТЛИЧНО/...). Шейдер только добавляет бегущий блик
// поверх этого цвета.
uniform float shimmer_speed : hint_range(0.0, 8.0) = 2.2;
uniform float band_width : hint_range(0.02, 1.0) = 0.22;
uniform float shimmer_strength : hint_range(0.0, 3.0) = 1.4;
uniform float diagonal : hint_range(0.0, 0.05) = 0.012;

// Уже завёрнутая по модулю 1.0 фаза (см. chart_manager.gd, _shimmer_phase) —
// ТАМ она же домножена на shimmer_speed и обёрнута ровно на периоде fract()
// (1.0), поэтому здесь больше никаких умножений на большие коэффициенты не
// требуется. Раньше сюда прилетало большое накопленное время, которое потом
// ещё домножалось на shimmer_speed (до x8) прямо в шейдере — на слабых
// мобильных GPU (highp во фрагментном шейдере необязателен по спеке OpenGL
// ES, драйвер может тихо понизить его до mediump) это ломало точность точно
// так же, как в node_2d.gdshader.
uniform highp float shimmer_phase = 0.0;

void fragment() {
	vec4 tex_color = texture(TEXTURE, UV);

	// Заворачиваем и пространственную часть тоже — экранные координаты
	// (FRAGCOORD) на широких экранах дают довольно большое diag_pos, а fract()
	// от большого числа страдает той же болезнью, что и sin() от большого числа.
	highp float diag_pos = fract((FRAGCOORD.x + FRAGCOORD.y) * diagonal);
	highp float band = fract(diag_pos - shimmer_phase + 1.0);
	float shine = smoothstep(band_width, 0.0, abs(band - 0.5)) * shimmer_strength;

	vec3 shimmered = tex_color.rgb + shine;
	COLOR = vec4(shimmered, tex_color.a) * COLOR;
}
