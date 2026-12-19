shader_type canvas_item;

// Настройки цветов (затемненные)
uniform vec4 color_deep : source_color = vec4(0.005, 0.02, 0.12, 1.0); // Очень глубокий синий
uniform vec4 color_mid : source_color = vec4(0.05, 0.3, 0.45, 1.0); // Темный аквамарин
uniform vec4 color_top : source_color = vec4(0.2, 0.45, 0.55, 0.8); // Приглушенный темно-голубой
uniform vec4 highlight_color : source_color = vec4(0.7, 0.7, 0.7, 0.4); // Менее яркие блики

// Настройки анимации. "speed" здесь ни на что напрямую не умножается —
// шейдер читает его только через background_beat_pulse.gd (который берёт
// это же значение материала и применяет ПЕРЕД тем, как завернуть фазы, см.
// комментарий у phase_wave_a ниже). Оставлен как uniform, чтобы регулировать
// общий темп волн одной ручкой в инспекторе, как и раньше.
uniform float speed = 0.5;
uniform float wave_complexity = 5.0; // Сложность волн
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.3; // Затемнение к краям экрана — ощущение глубины
uniform vec4 ray_color : source_color = vec4(0.85, 1.0, 1.0, 1.0); // Цвет луча света сверху
uniform float ray_strength : hint_range(0.0, 1.0) = 0.25;

// Качество фона (настройка "Фон" в меню, Settings.background_quality) —
// сколько слоёв картинки реально считать на пиксель. Шейдер очень грузит
// слабые мобильные GPU (микрофризы для ритм-игры критичны), поэтому уровни
// отрезают самое дорогое первым:
//   3 — всё: обе волны, дальний слой, каустики, луч (как было всегда)
//   2 — без каустик и дальнего слоя (два самых тяжёлых noise/sin-блока)
//   1 — только одна волна w1 + её блики
//   0 — голый градиент с виньеткой, вообще без анимации (скрипт при этом
//       ещё и глушит _process — униформы фаз не обновляются)
// Ветвление по uniform для GPU дёшево: значение одно на весь вызов отрисовки,
// все пиксели идут одной и той же веткой.
uniform int quality : hint_range(0, 3) = 3;

// Обновляется скриптом background_beat_pulse.gd каждый кадр на основе
// реального BPM трека (Rhythm.get_bpm()) — 1.0 точно на бите, дальше
// плавно затухает до следующего удара. Не считаем биты сами внутри
// шейдера, чтобы не завести свой рассинхронизирующийся таймер.
uniform float beat_pulse : hint_range(0.0, 1.0) = 0.0;

// --- Независимые "фазы" вместо одного растущего TIME ---
//
// У каждой фазы своя частота, и каждая сама заворачивается по модулю TAU
// (ровно один период синуса) в GDScript, на честной двойной точности CPU —
// GPU вообще не участвует в этом заворачивании. Поэтому в шейдер никогда не
// прилетает большое число — а на бюджетных мобильных GPU, где поддержка
// highp во фрагментном шейдере необязательна по спеке OpenGL ES (и слабые
// чипы часто её тихо понижают до mediump), именно большие числа внутри
// sin() рассыпаются на "квадратики". См. background_beat_pulse.gd.
uniform highp float phase_wave_a = 0.0; // основная волна (w1)
uniform highp float phase_wave_b = 0.0; // вложенный синус внутри w1
uniform highp float phase_wave_c = 0.0; // основная фаза w2
uniform highp float phase_wave_d = 0.0; // вторичный синус w2
uniform highp float phase_wave_e = 0.0; // дальний/глубокий слой (параллакс)
uniform highp float phase_ray = 0.0; // медленный дрейф луча света сверху
uniform highp float phase_caustic = 0.0; // мерцающие блики-каустики (доп. эффект, см. caustic_pattern)
uniform float caustic_strength : hint_range(0.0, 1.0) = 0.18; // сила мерцающих бликов-каустик

// Функция для генерации псевдослучайных чисел.
// ВАЖНО: явно помечена highp — на мобильных GPU шейдеры по умолчанию
// считаются в mediump (16 бит), и sin(x)*43758.54 в такой точности даёт
// не случайный шум, а грубую "лесенку" — волны рассыпаются на квадраты.
// В highp (32 бита) это классический и корректно работающий хэш.
highp float random(highp vec2 uv) {
    return fract(sin(dot(uv.xy, vec2(12.9898,78.233))) * 43758.5453123);
}

// Улучшенная функция шума для волн
highp float noise(highp vec2 st) {
    highp vec2 i = floor(st);
    highp vec2 f = fract(st);
    highp float a = random(i);
    highp float b = random(i + vec2(1.0, 0.0));
    highp float c = random(i + vec2(0.0, 1.0));
    highp float d = random(i + vec2(1.0, 1.0));
    vec2 u = f*f*(3.0-2.0*f);
    return mix(a, b, u.x) + (c - a)*u.y*(1.0-u.x) + (d - b)*u.x*u.y;
}

// Превращает "растущую" (и заворачиваемую на CPU по модулю TAU, см.
// background_beat_pulse.gd) фазу в точку на окружности заданного радиуса.
// В отличие от sin()/cos(), noise() НЕ периодична по TAU — раньше фаза
// подставлялась в noise() напрямую как линейное смещение, и в момент
// каждого заворота (фаза скачком падала с ~TAU обратно к 0) узор шума
// резко дёргался, хотя сама фаза для sin() оставалась математически
// непрерывной. На глаз это читалось как рывок/"склейка видео" на волнах
// примерно раз в 10-15 секунд. Круговая траектория (cos, sin) физически
// непрерывна и замыкается сама на себя идеально — скачков быть не может.
highp vec2 loop_uv(highp float phase, float radius) {
    return vec2(cos(phase), sin(phase)) * radius;
}

// Мелкие мерцающие блики-каустики — как будто свет играет через рябь воды
// (доп. эффект, "как волны на PS3"). Построена только на вложенных sin()/
// cos(), НО периодичность по TAU сохраняется только если фаза входит в
// sin() с ЦЕЛЫМ множителем: sin(phase * 1.6) на завороте фазы (TAU -> 0)
// скачет, потому что 1.6*TAU — не период синуса. Именно такие дробные
// множители (1.6/1.3/0.8) тут и стояли — каустики дёргались раз в
// ~TAU/0.35 с, как плохо склеенное видео. Теперь только целые гармоники
// (phase, phase*2), разные у c1 и c2, чтобы слои не шагали в ногу.
highp float caustic_pattern(highp vec2 uv, highp float phase) {
    highp vec2 p = uv * 9.0;
    highp float c1 = sin(p.x + sin(p.y * 1.3 + phase * 2.0) * 2.2 + phase);
    highp float c2 = sin(p.y * 1.15 - sin(p.x * 0.85 - phase) * 2.2 - phase * 2.0);
    return pow(clamp(c1 * c2, 0.0, 1.0), 3.0);
}

void fragment() {
    vec2 uv = UV;

    // 1. Сложный градиент фона
    float gradient = smoothstep(0.0, 1.0, uv.y);
    vec3 bg_color = mix(color_top.rgb, color_deep.rgb, gradient);
    bg_color = mix(bg_color, color_mid.rgb, smoothstep(0.4, 0.6, uv.y));

    vec3 final_color = bg_color;

    // 2. Дальний/глубокий слой — крупнее, медленнее и тусклее основных волн,
    // создаёт ощущение параллакса: будто под ярким верхним течением есть
    // ещё один, более глубокий и далёкий пласт воды. Рисуется ПЕРЕД
    // основными волнами, чтобы визуально читаться как "позади" них.
    // ТОЛЬКО на высоком качестве: лишний noise() на пиксель.
    if (quality >= 3) {
        highp vec2 w_uv_far = uv * wave_complexity * 0.35;
        float w3 = sin(w_uv_far.x + phase_wave_e) * 0.35 + 0.45;
        w3 += noise(w_uv_far * 0.6 + loop_uv(phase_wave_e, 1.6)) * 0.15;
        float wave_glow3 = smoothstep(0.4, 0.0, abs(uv.y - w3)) * 0.22;
        final_color = mix(final_color, color_deep.rgb * 1.4, clamp(wave_glow3, 0.0, 1.0));
    }

    // 3. Глянцевые, преломляющие 'swooshes' (передний план).
    // Низкое качество (1) оставляет только первую волну, оч. низкое (0)
    // пропускает блок целиком — остаётся голый градиент.
    if (quality >= 1) {
        highp vec2 w_uv = uv * wave_complexity;

        // Первая волна (глобальная)
        float w1 = sin(w_uv.x + phase_wave_a + sin(w_uv.y * 1.5 + phase_wave_b)) * 0.3 + 0.5;
        w1 += noise(w_uv * 0.5 + loop_uv(phase_wave_a, 2.2)) * 0.2;

        // Глянцевые края (эффект стекла) - уменьшена интенсивность свечения
        float wave_line1 = smoothstep(0.015, 0.0, abs(uv.y - w1));
        float wave_glow1 = smoothstep(0.2, 0.0, abs(uv.y - w1)) * 0.25;
        float total_wave1 = (wave_line1 + wave_glow1);

        // Глянцевые блики поверх волн (снижена яркость бликов); множители
        // цвета снижены, чтобы избежать пересвета
        float wave_highlights = smoothstep(0.05, 0.0, abs(uv.y - w1)) * 0.15;
        final_color = mix(final_color, color_top.rgb * 0.9, clamp(total_wave1 * 0.6, 0.0, 1.0));

        // Вторая волна (более сложная) — со среднего качества и выше:
        // в ней два самых дорогих слагаемых блока (noise + лишний sin)
        if (quality >= 2) {
            float w2 = sin(w_uv.x * 1.3 - phase_wave_c + noise(w_uv * 2.0 - loop_uv(phase_wave_a, 2.2)) * 1.0) * 0.25 + 0.6;
            w2 += sin(w_uv.y * 2.0 + phase_wave_d) * 0.1;

            float wave_line2 = smoothstep(0.02, 0.0, abs(uv.y - w2));
            float wave_glow2 = smoothstep(0.25, 0.0, abs(uv.y - w2)) * 0.2;
            float total_wave2 = (wave_line2 + wave_glow2);

            wave_highlights = max(wave_highlights, smoothstep(0.06, 0.0, abs(uv.y - w2)) * 0.1);
            final_color = mix(final_color, color_mid.rgb * 0.95, clamp(total_wave2 * 0.5, 0.0, 1.0));
        }

        // Блики чуть разгораются в такт биту трека (beat_pulse) — сдержанно,
        // чтобы не отвлекать резким миганием, между ударами гаснут до исходных
        float pulsed_highlights = clamp(wave_highlights * (1.0 + beat_pulse * 1.0), 0.0, 1.0);
        final_color = mix(final_color, highlight_color.rgb * (1.0 + beat_pulse * 0.25), pulsed_highlights);
    }

    // 4. Мерцающие каустики — тонкая рябь бликов поверх волн, живой свет,
    // играющий сквозь воду (доп. эффект — "как волны на PS3"). Чуть ярче
    // ближе к центру экрана и разгорается в такт биту, как обычные блики.
    // ТОЛЬКО на высоком качестве: связка вложенных sin() на каждый пиксель.
    if (quality >= 3) {
        float caustics = caustic_pattern(uv, phase_caustic) * caustic_strength;
        caustics *= smoothstep(0.0, 0.5, 1.0 - abs(uv.y - 0.5) * 0.6);
        final_color += highlight_color.rgb * caustics * (0.7 + beat_pulse * 0.6);
    }

    // 5. Луч света сверху — мягкий, медленно смещается по горизонтали и
    // гаснет к низу экрана (солнечный свет, рассеивающийся с глубиной).
    // Дёшево (одна sin/pow пара, без noise()), поэтому живёт уже со среднего.
    if (quality >= 2) {
        highp float ray_shear = (uv.x + uv.y * 0.25) * 6.0 - phase_ray;
        float ray = pow(max(sin(ray_shear), 0.0), 10.0);
        ray *= smoothstep(1.0, -0.15, uv.y);
        ray *= (0.6 + beat_pulse * 0.5);
        final_color += ray_color.rgb * ray * ray_strength;
    }

    // 6. Виньетка — мягкое затемнение к краям экрана, усиливает ощущение
    // глубины вместе с дальним слоем w3 и лучом выше. Живёт на ВСЕХ уровнях
    // качества, включая голый градиент — она почти бесплатна.
    float dist_from_center = length(uv - 0.5);
    float vignette = smoothstep(0.3, 0.75, dist_from_center);
    final_color *= 1.0 - vignette * vignette_strength;

    COLOR = vec4(final_color, 1.0);
}
