shader_type canvas_item;

// Радиальное размытие от центра / zoom blur (триггер чарта FX_ZOOM_BLUR,
// см. fx_controller.gd) — картинку "всасывает" к центру экрана, края
// смазываются радиальными штрихами. Вместе с тряской даёт эффект удара.
//
// ВСЕГО 6 сэмплов экрана — сознательный потолок для слабых мобильных GPU:
// это полноэкранный эффект, каждый лишний сэмпл умножается на все пиксели
// экрана. На 6 сэмплах смаз чуть "ступенчатый" на пике — приемлемая цена.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
// Максимальная длина смаза как доля расстояния до центра — 0.06 значит
// "крайние пиксели смазываются на 6% пути к центру"
uniform float max_strength : hint_range(0.0, 0.2) = 0.06;

const int SAMPLES = 6;

void fragment() {
	vec2 to_center = SCREEN_UV - vec2(0.5);
	float strength = max_strength * intensity;

	vec3 acc = vec3(0.0);
	for (int i = 0; i < SAMPLES; i++) {
		float t = float(i) / float(SAMPLES - 1);
		acc += texture(screen_tex, SCREEN_UV - to_center * strength * t).rgb;
	}
	COLOR = vec4(acc / float(SAMPLES), 1.0);
}
