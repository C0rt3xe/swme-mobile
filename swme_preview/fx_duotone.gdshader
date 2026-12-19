shader_type canvas_item;

// Duotone (триггер чарта FX_DUOTONE, см. fx_controller.gd) — вся сцена
// в два цвета: тени уходят в color_dark, света в color_light, между ними
// плавный градиент по яркости. Как ЧБ, но с характером — цветовая пара
// задаёт настроение секции. Пара настраивается в инспекторе материала
// (FxLayer -> DuotoneRect -> Material); в чарте пока не параметризуется.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 color_dark : source_color = vec4(0.09, 0.04, 0.28, 1.0);
uniform vec4 color_light : source_color = vec4(1.0, 0.85, 0.45, 1.0);

void fragment() {
	vec3 scr = texture(screen_tex, SCREEN_UV).rgb;
	float lum = dot(scr, vec3(0.299, 0.587, 0.114));
	// smoothstep слегка поджимает края: совсем тёмное честно падает в
	// color_dark, совсем светлое — в color_light, без грязных хвостов
	vec3 duo = mix(color_dark.rgb, color_light.rgb, smoothstep(0.04, 0.96, lum));
	COLOR = vec4(mix(scr, duo, intensity), 1.0);
}
