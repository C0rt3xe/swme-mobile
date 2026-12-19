shader_type canvas_item;

// Пикселизация всего экрана (триггер чарта FX_PIXELATE, см. fx_controller.gd).
// intensity плавно ведёт размер "пикселя" от 1 (нет эффекта) до
// max_pixel_size — поэтому появление эффекта само по себе выглядит как
// анимация: картинка постепенно "рассыпается" на всё более крупные квадраты,
// а к концу эффекта собирается обратно.
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float max_pixel_size : hint_range(2.0, 64.0) = 5.0;

void fragment() {
	float px = max(1.0, mix(1.0, max_pixel_size, intensity));
	// Размер экрана в пикселях — обратная величина к SCREEN_PIXEL_SIZE
	vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
	// Прибиваем UV к центру ближайшей клетки px на px экранных пикселей
	vec2 uv = (floor(SCREEN_UV * screen_size / px) + 0.5) * px / screen_size;
	COLOR = vec4(texture(screen_tex, uv).rgb, 1.0);
}
