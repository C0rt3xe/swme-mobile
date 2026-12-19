shader_type canvas_item;

// ЧБ-фильтр поверх всего экрана (триггер чарта FX_BW, см. fx_controller.gd).
// Читает уже отрисованный кадр через hint_screen_texture — рект с этим
// материалом лежит в FxLayer ПОВЕРХ геймплея и HUD, поэтому обесцвечивается
// вся картинка целиком, как пост-эффект в видеоредакторе.
//
// intensity — единственная анимируемая ручка (0 = эффекта нет, 1 = полный
// ЧБ). fx_controller.gd плавно ведёт её вверх при появлении эффекта и вниз
// перед его концом — сам шейдер про время ничего не знает.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 scr = texture(screen_tex, SCREEN_UV);
	// Классические веса яркости (Rec. 601) — зелёный вносит больше всего,
	// синий меньше всего, как воспринимает глаз
	float gray = dot(scr.rgb, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(mix(scr.rgb, vec3(gray), intensity), 1.0);
}
