shader_type canvas_item;
// 界面试验稿换页时盖在画面上的那一层（scripts/uis/lab/lab_base.gd 的 _swap）。
// 盖上去（progress 从 0 到 1）：旧的一页沉下去；盖严了换页；再揭开（1 到 0）：新的一页露出来。
//   mode 0  光圈：整个画面沉进夜里，只剩提灯底下那一圈亮着。圈往灯底下收是盖，从灯底下往外扩是揭（提灯那一版）
//   mode 1  卷帘：一道边带着轴的影子从一边扫到另一边（长卷那一版）
//   mode 2  墨点：一团边上毛糙的墨从一点化开（跳格子那一版）
// progress 0 是一点没盖，1 是全盖住
uniform int mode = 0;
uniform vec2 centre = vec2(0.5, 0.5);     // 从画面上的哪一点盖起（宽、高各是几分之几）
uniform float progress = 0.0;
uniform float aspect = 1.6;
uniform float keep = 0.085;               // mode 0：盖严的时侯灯底下还留着多大的圈（画面高的几分之几）
uniform float dir = 1.0;                  // mode 1：1 是从右往左扫，-1 是从左往右
uniform vec3 dark: source_color = vec3(0.008, 0.016, 0.028);
uniform vec3 warm: source_color = vec3(1.0, 0.70, 0.34);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 p = vec2(UV.x * aspect, UV.y);      // 等比坐标：画面的高是 1
	vec2 c = centre * vec2(aspect, 1.0);
	float cover = 0.0;
	vec3 col = dark;

	if (mode == 0) {
		// 从比画面还大的圈收到灯底下：先是飞快地收到画面边上，再稳稳地收到灯底下
		float d = distance(p, c);
		float k = 1.0 - progress;
		float r = keep + (2.4 - keep) * k * k;
		float soft = 0.035 + 0.30 * (1.0 - progress);
		cover = smoothstep(r - soft, r + soft, d);
		// 圈的边上有一线暖光：像灯照出来的那道边
		float rim = exp(-pow((d - r) / (soft * 0.9 + 0.004), 2.0));
		col += warm * rim * 0.30;
	} else if (mode == 1) {
		// 边从画面右边外头扫到左边外头
		float e = mix(aspect + 0.35, -0.35, progress);
		if (dir < 0.0) {
			e = aspect - e;
			cover = smoothstep(e - 0.012, e + 0.012, p.x);
		} else {
			cover = 1.0 - smoothstep(e - 0.012, e + 0.012, p.x);
		}
		// 没盖住的那一边，贴着边有一道轴压出来的影子，再一条轴上反的光
		float front = (e - p.x) * dir;         // 离边多远（没盖住的那一边是正的）
		float shade = exp(-pow((front - 0.06) / 0.11, 2.0)) * 0.50;
		float gloss = exp(-pow((front - 0.012) / 0.006, 2.0));
		cover = max(cover, shade * (1.0 - cover));
		col += warm * gloss * 0.45;
	} else {
		// 墨点：半径按 progress 长，边上是两种粗细的噪声，长得哪儿快哪儿慢
		float d = distance(p, c);
		float n = vnoise(p * 5.0 + vec2(7.3, 1.7)) * 0.6 + vnoise(p * 13.0 + vec2(2.1, 9.4)) * 0.4;
		float r = progress * 1.8 * (0.70 + 0.55 * n);
		cover = 1.0 - smoothstep(r - 0.014, r + 0.014, d);
		// 墨化开的地方边上积得厚一点
		col += vec3(0.10, 0.15, 0.19) * exp(-pow((d - r) / 0.03, 2.0)) * (1.0 - smoothstep(0.9, 1.0, progress));
	}

	// 盖严了以后四角更黑一点，揭开的时侯中间先亮
	COLOR = vec4(col, clamp(cover, 0.0, 1.0));
}
