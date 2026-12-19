shader_type canvas_item;

// Инверсия цветов всего экрана (триггер чарта FX_INVERT, см. fx_controller.gd).
// Негатив: каждый канал отражается вокруг середины. intensity плавно ведёт
// картинку в негатив и обратно — на полпути (0.5) всё сходится к серому,
// поэтому переход выглядит как короткий "провал" в серость и выныривание
// уже в вывернутых цветах.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 scr = texture(screen_tex, SCREEN_UV).rgb;
	COLOR = vec4(mix(scr, vec3(1.0) - scr, intensity), 1.0);
}
