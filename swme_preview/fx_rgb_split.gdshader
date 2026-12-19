shader_type canvas_item;

// Хроматическая аберрация в такт биту (триггер чарта FX_RGB_SPLIT, см.
// fx_controller.gd) — под хардстайл/фонк. Красный и синий каналы разъезжаются
// ОТ ЦЕНТРА экрана: в центре, где идёт дорожка нот, расхождение минимальное,
// к краям растёт. Так эффект бьёт по глазам, но не мешает читать ноты — в
// отличие от равномерного сдвига по всему кадру.
//
// fx_beat (0..1) считает CPU в fx_controller.gd по сетке долей чарта (тот же
// приём, что у пульса зума камеры и бликов фона): 1 = точно на удар, дальше
// спад к следующему. Держать в шейдере собственный таймер нельзя — он поплыл
// бы относительно музыки на первой же смене темпа.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float fx_beat : hint_range(0.0, 1.0) = 0.0;

// Постоянный разъезд, есть всегда, пока эффект включён
uniform float split_px : hint_range(0.0, 40.0) = 2.0;
// Добавка ровно на пике удара — она и делает "пульс на кик"
uniform float beat_split_px : hint_range(0.0, 80.0) = 9.0;
// Во сколько раз сильнее расходится у краёв кадра, чем в центре
uniform float edge_boost : hint_range(1.0, 4.0) = 1.6;

void fragment() {
	vec2 from_center = SCREEN_UV - vec2(0.5);
	// 0 в центре, ~1 у края. Пропорции экрана намеренно НЕ выравниваем:
	// на вытянутом телефоне это даёт чуть более сильный разъезд по низу и
	// верху кадра, где как раз счёт и комбо, а не по дорожке.
	float radial = clamp(length(from_center) * 2.0, 0.0, 1.0);

	float amount_px = (split_px + beat_split_px * fx_beat) * intensity
		* mix(1.0 / edge_boost, edge_boost, radial);

	// Направление сдвига — строго от центра. Крошечная добавка спасает от
	// деления на ноль ровно в центральном пикселе (normalize(vec2(0.0))
	// на части мобильных GPU даёт NaN и чёрную точку).
	vec2 shift = normalize(from_center + vec2(1e-5)) * amount_px * SCREEN_PIXEL_SIZE;

	COLOR = vec4(
		texture(screen_tex, SCREEN_UV + shift).r,
		texture(screen_tex, SCREEN_UV).g,
		texture(screen_tex, SCREEN_UV - shift).b,
		1.0
	);
}
